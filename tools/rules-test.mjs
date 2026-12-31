// Checks database.rules.json against the Firebase emulator: what must be allowed and what must be refused.
//   npm i --no-save firebase-tools @firebase/rules-unit-testing firebase   (in the repo folder)
//   npx firebase emulators:start --only database --project demo-isp
//   node tools/rules-test.mjs
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import fs from 'fs';
import { ref, get, set, update, runTransaction, increment } from 'firebase/database';
const env = await initializeTestEnvironment({ projectId: 'demo-isp', database: { host: '127.0.0.1', port: 9000, rules: fs.readFileSync(new URL('../database.rules.json', import.meta.url), 'utf8') } });
const db = (u) => (u === 'adm' ? env.authenticatedContext(u, { email: 'panel.admin@iraqi-student-platform.app' }) : u ? env.authenticatedContext(u) : env.unauthenticatedContext()).database();
const seedRaw = async (path, v) => env.withSecurityRulesDisabled(async (c) => { await set(ref(c.database(), path), v); });
// a student's record always has a name (the rules refuse a bare one), so test records get one unless they set it
const seed = (path, v) => seedRaw(path, /^users\/[^/]+$/.test(path) && v && typeof v === 'object' && !('fullName' in v) ? { fullName: 'طالب', ...v } : v);
let pass = 0, fail = 0;
const ok = async (name, p) => { try { await assertSucceeds(p); pass++; } catch (e) { fail++; console.log('SHOULD PASS:', name, String(e.message || e).slice(0, 200)); } };
const no = async (name, p) => { try { await assertFails(p); pass++; } catch (e) { fail++; console.log('SHOULD FAIL:', name, String(e.message || e).slice(0, 200)); } };
const U = (u, o) => update(ref(db(u)), o);
const now = Date.now();
await env.clearDatabase();

// admin
await no('student makes himself admin', set(ref(db('bob'), 'admins/bob'), true));
await ok('panel adds an admin', set(ref(db('adm'), 'admins/helper'), true));
await ok('listed admin reads root', get(ref(db('helper'), '/')));
await ok('admin reads root', get(ref(db('adm'), '/')));
await no('student reads root', get(ref(db('u1'), '/')));
await ok('admin writes news', set(ref(db('adm'), 'news/1'), { id: 1, title: 'x' }));
await no('student writes news', set(ref(db('u1'), 'news/2'), { title: 'x' }));
await ok('guest reads news', get(ref(db(null), 'news')));
await ok('admin writes resource file', set(ref(db('adm'), 'resourceFiles/1'), 'data:application/pdf;base64,AAAA'));
await no('student writes resource file', set(ref(db('u1'), 'resourceFiles/2'), 'data:x'));
await ok('guest reads resource file', get(ref(db(null), 'resourceFiles/1')));
await no('resource file must be a string', set(ref(db('adm'), 'resourceFiles/3'), { a: 1 }));
await ok('student joins the hall', set(ref(db('u1'), 'hall/u1'), { n: 'علي', g: 'بغداد', a: 'data:image/jpeg;base64,AAAA', at: now }));
await no('student joins as someone else', set(ref(db('u1'), 'hall/u2'), { n: 'x', at: now }));
await no('hall time in the future', set(ref(db('u1'), 'hall/u1'), { n: 'علي', at: now + 3600000 }));
await no('hall extra field', set(ref(db('u1'), 'hall/u1'), { n: 'علي', at: now, x: 1 }));
await no('hall photo too big', set(ref(db('u1'), 'hall/u1'), { n: 'علي', at: now, a: 'x'.repeat(9000) }));
await ok('signed student reads the hall', get(ref(db('u2'), 'hall')));
await no('guest reads the hall', get(ref(db(null), 'hall')));
await ok('student leaves the hall', set(ref(db('u1'), 'hall/u1'), null));
await ok('post a forum thread', set(ref(db('u1'), 'forumThreads/10'), { id: 10, subject: 'math', kind: 'q', title: 'سؤال', body: 'نص', authorUid: 'u1', authorName: 'a', answersCount: 0 }));
await no('forum thread as someone else', set(ref(db('u1'), 'forumThreads/11'), { id: 11, body: 'x', authorUid: 'u2' }));
await no('forum thread bad kind', set(ref(db('u1'), 'forumThreads/12'), { id: 12, body: 'x', kind: 'spam', authorUid: 'u1' }));
await no('forum thread body too long', set(ref(db('u1'), 'forumThreads/13'), { id: 13, body: 'x'.repeat(3100), authorUid: 'u1' }));
await ok('author marks the best answer', set(ref(db('u1'), 'forumThreads/10/best'), 5));
await no('other marks the best answer', set(ref(db('u2'), 'forumThreads/10/best'), 6));
await no('best answer must be a number', set(ref(db('u1'), 'forumThreads/10/best'), 'x'));
await ok('other answers the thread', set(ref(db('u2'), 'forumAnswers/10/5'), { id: 5, body: 'جواب', authorUid: 'u2' }));
await no('answer too long', set(ref(db('u2'), 'forumAnswers/10/6'), { id: 6, body: 'x'.repeat(2100), authorUid: 'u2' }));
await ok('helpful vote on an answer', set(ref(db('u1'), 'forumAnswers/10/5/likes/u1'), true));
await no('vote as someone else', set(ref(db('u1'), 'forumAnswers/10/5/likes/u2'), true));
await no('edit someone else answer', set(ref(db('u1'), 'forumAnswers/10/5/body'), 'x'));
await ok('author deletes own thread', set(ref(db('u1'), 'forumThreads/10'), null));
await no('other deletes a thread', (async () => { await seed('forumThreads/20', { id: 20, body: 'x', authorUid: 'u1' }); await set(ref(db('u2'), 'forumThreads/20'), null); })());
// news reactions
await ok('student reacts like', U('u1', { 'userNewsReact/u1/5': 'like', 'newsReactCounts/5/like': 1 }));
await no('inflate a counter alone', U('u2', { 'newsReactCounts/5/like': 2 }));
await no('count by two', U('u2', { 'userNewsReact/u2/5': 'like', 'newsReactCounts/5/like': 3 }));
await ok('second student reacts like', U('u2', { 'userNewsReact/u2/5': 'like', 'newsReactCounts/5/like': 2 }));
await ok('student switches to love', U('u1', { 'userNewsReact/u1/5': 'love', 'newsReactCounts/5/like': 1, 'newsReactCounts/5/love': 1 }));
await no('switch without lowering the old count', U('u2', { 'userNewsReact/u2/5': 'sad', 'newsReactCounts/5/sad': 1 }));
await no('unknown reaction', U('u3', { 'userNewsReact/u3/5': 'cry', 'newsReactCounts/5/cry': 1 }));
await ok('student removes the reaction', U('u1', { 'userNewsReact/u1/5': null, 'newsReactCounts/5/love': 0 }));
await no('lower a count of someone else reaction', U('u3', { 'newsReactCounts/5/like': 0 }));
await no('write another student reaction', set(ref(db('u3'), 'userNewsReact/u1/5'), 'angry'));
await ok('guest reads the counts', get(ref(db(null), 'newsReactCounts')));
await no('read another student reactions', get(ref(db('u3'), 'userNewsReact/u1')));
await ok('admin writes admission', set(ref(db('adm'), 'admission/base/med'), 98));
await no('student writes admission', set(ref(db('u1'), 'admission/base/med'), 60));
await ok('guest reads admission', get(ref(db(null), 'admission')));
await no('guest reads users', get(ref(db(null), 'users')));
await no('student reads every record', get(ref(db('u1'), 'users')));
await no('student reads another record', get(ref(db('u1'), 'users/u2')));
await ok('student reads own record', get(ref(db('u1'), 'users/u1')));
await ok('public directory entry', set(ref(db('u1'), 'pub/u1'), { n: 'علي', s: '12345', g: 'بغداد' }));
// غرفتنا
const rm1 = { meta: { host: 'u1', title: 'غرفة', at: Date.now() }, members: { u1: { n: 'علي', c: 'lulu', s: 0, st: 's', at: Date.now(), m: 0, j: Date.now() } } };
await ok('create 3D room', set(ref(db('u1'), 'rmRooms/abc123'), rm1));
await no('create room with someone else as host', set(ref(db('u2'), 'rmRooms/abc999'), { meta: { host: 'u1', title: 'x', at: 1 }, members: { u2: { n: 'x', c: 'lulu', s: 0 } } }));
await ok('join 3D room', set(ref(db('u2'), 'rmRooms/abc123/members/u2'), { n: 'سارة', c: 'mimi', s: 1, st: 's', at: Date.now(), m: 0, j: Date.now() }));
await no('join with a bad character id', set(ref(db('u3'), 'rmRooms/abc123/members/u3'), { n: 'x', c: 'BAD ID!', s: 2 }));
// قطار الدراسة
const tr1 = { meta: { host: 'u1', r: 'bgbs', mins: 45, at: now }, members: { u1: { n: 'علي', car: 0, st: 'w', at: now } } };
await ok('make a study train', set(ref(db('u1'), 'trains/123456'), tr1));
await no('train id must be 6 digits', set(ref(db('u1'), 'trains/abc'), tr1));
await no('train with someone else as host', set(ref(db('u2'), 'trains/223456'), { meta: { host: 'u1', r: 'bgbs', mins: 45, at: now }, members: { u2: { n: 'x', car: 0, st: 'w', at: now } } }));
await no('train already moved on at creation', set(ref(db('u1'), 'trains/323456'), { ...tr1, run: { km: 500, at: now, by: 'u1' } }));
await no('train trip too long', set(ref(db('u1'), 'trains/423456'), { ...tr1, meta: { ...tr1.meta, mins: 999 } }));
await ok('ride a friend train', set(ref(db('u2'), 'trains/123456/members/u2'), { n: 'سارة', car: 1, st: 's', at: now, m: 0 }));
await no('ride as someone else', set(ref(db('u2'), 'trains/123456/members/u3'), { n: 'x', car: 2, st: 's', at: now }));
await no('rider with a bad state', set(ref(db('u2'), 'trains/123456/members/u2'), { n: 'سارة', car: 1, st: 'zz', at: now }));
await no('rider with an extra field', set(ref(db('u2'), 'trains/123456/members/u2'), { n: 'سارة', car: 1, st: 's', at: now, x: 1 }));
await no('ride a train that is not there', set(ref(db('u2'), 'trains/999999/members/u2'), { n: 'سارة', car: 1, st: 's', at: now }));
await no('move the train before it sets off', set(ref(db('u1'), 'trains/123456/run'), { km: 0, at: { '.sv': 'timestamp' }, by: 'u1' }));
await no('rider sets the train off', update(ref(db('u2'), 'trains/123456/meta'), { go: now }));
await ok('host sets the train off', update(ref(db('u1'), 'trains/123456/meta'), { go: now }));
await ok('rider drives the train', set(ref(db('u2'), 'trains/123456/run'), { km: 0.5, at: { '.sv': 'timestamp' }, by: 'u2' }));
await no('drive as someone else', set(ref(db('u2'), 'trains/123456/run'), { km: 0.6, at: { '.sv': 'timestamp' }, by: 'u1' }));
await no('jump the train far ahead', set(ref(db('u2'), 'trains/123456/run'), { km: 400, at: { '.sv': 'timestamp' }, by: 'u2' }));
await no('drive the train backwards', set(ref(db('u2'), 'trains/123456/run'), { km: 0.1, at: { '.sv': 'timestamp' }, by: 'u2' }));
await no('a stranger drives the train', set(ref(db('u3'), 'trains/123456/run'), { km: 0.6, at: { '.sv': 'timestamp' }, by: 'u3' }));
await ok('signed student reads a train', get(ref(db('u3'), 'trains/123456')));
await no('guest reads a train', get(ref(db(null), 'trains/123456')));
await no('rider deletes the train', set(ref(db('u2'), 'trains/123456'), null));
await ok('rider gets off', set(ref(db('u2'), 'trains/123456/members/u2'), null));
await ok('host ends the train', set(ref(db('u1'), 'trains/123456'), null));
// غرفتي: the big room and its chat
const rh1 = { meta: { host: 'u1', at: now }, members: { u1: { n: 'علي', k: 'b0-0-0-1', on: false, at: now } } };
await ok('make a big room', set(ref(db('u1'), 'roomHalls/246810'), rh1));
await no('big room id must be 6 digits', set(ref(db('u1'), 'roomHalls/abc'), rh1));
await no('big room with someone else as host', set(ref(db('u2'), 'roomHalls/346810'), { ...rh1, members: { u2: { n: 'x', k: '', on: false, at: now } } }));
await no('big room with an extra field', set(ref(db('u1'), 'roomHalls/446810'), { ...rh1, x: 1 }));
await ok('signed student sees who is in a big room', get(ref(db('u3'), 'roomHalls/246810/members')));
await no('guest sees who is in a big room', get(ref(db(null), 'roomHalls/246810/members')));
await ok('come into a friend big room', set(ref(db('u2'), 'roomHalls/246810/members/u2'), { n: 'زهراء', k: 'g0-1-2-1', on: true, at: now }));
await ok('come in before choosing a look', set(ref(db('u3'), 'roomHalls/246810/members/u3'), { n: 'نور', k: '', on: false, at: now }));
await no('a look that is not one', set(ref(db('u3'), 'roomHalls/246810/members/u3'), { n: 'نور', k: '<b>', on: false, at: now }));
await no('row with an extra field (big room)', set(ref(db('u2'), 'roomHalls/246810/members/u2'), { n: 'زهراء', k: '', on: true, at: now, x: 1 }));
await no('write someone else row (big room)', set(ref(db('u2'), 'roomHalls/246810/members/u1'), { n: 'x', k: '', on: true, at: now }));
await no('come into a big room that is not there', set(ref(db('u2'), 'roomHalls/111112/members/u2'), { n: 'x', k: '', on: true, at: now }));
await ok('a member writes in the chat', set(ref(db('u2'), 'roomHalls/246810/chat/m1'), { u: 'u2', n: 'زهراء', m: 'منو خلص الفصل؟', at: now }));
await ok('a member reads the chat', get(ref(db('u1'), 'roomHalls/246810/chat')));
await no('someone outside reads the chat', get(ref(db('u4'), 'roomHalls/246810/chat')));
await no('someone outside writes in the chat', set(ref(db('u4'), 'roomHalls/246810/chat/m2'), { u: 'u4', n: 'x', m: 'hi', at: now }));
await no('write in the chat as someone else', set(ref(db('u2'), 'roomHalls/246810/chat/m3'), { u: 'u1', n: 'علي', m: 'hi', at: now }));
await no('a chat message too long', set(ref(db('u2'), 'roomHalls/246810/chat/m4'), { u: 'u2', n: 'زهراء', m: 'x'.repeat(201), at: now }));
await no('an empty chat message', set(ref(db('u2'), 'roomHalls/246810/chat/m5'), { u: 'u2', n: 'زهراء', m: '', at: now }));
await no('a chat message dated long ago', set(ref(db('u2'), 'roomHalls/246810/chat/m6'), { u: 'u2', n: 'زهراء', m: 'hi', at: now - 3600000 }));
await no('change a chat message', set(ref(db('u2'), 'roomHalls/246810/chat/m1'), { u: 'u2', n: 'زهراء', m: 'غيرتها', at: now }));
await no('another member deletes a fresh message', set(ref(db('u3'), 'roomHalls/246810/chat/m1'), null));
await seed('roomHalls/246810/chat/old', { u: 'u2', n: 'زهراء', m: 'old', at: now - 2 * 86400000 });
await ok('a member clears a message older than a day', set(ref(db('u3'), 'roomHalls/246810/chat/old'), null));
await ok('the host deletes a message', set(ref(db('u1'), 'roomHalls/246810/chat/m1'), null));
await ok('writer deletes own message', (async () => { await set(ref(db('u2'), 'roomHalls/246810/chat/m7'), { u: 'u2', n: 'زهراء', m: 'x', at: now }); await set(ref(db('u2'), 'roomHalls/246810/chat/m7'), null); })());
await no('a member takes someone out', set(ref(db('u2'), 'roomHalls/246810/members/u3'), null));
await ok('the host takes someone out', set(ref(db('u1'), 'roomHalls/246810/members/u3'), null));
await no('a member deletes the big room', set(ref(db('u2'), 'roomHalls/246810'), null));
await ok('a member leaves', set(ref(db('u2'), 'roomHalls/246810/members/u2'), null));
await ok('the host leaves', set(ref(db('u1'), 'roomHalls/246810/members/u1'), null));
await ok('the last one out takes the empty room away', set(ref(db('u1'), 'roomHalls/246810'), null));
await seed('users/u1', { fullName: 'علي' }); await ok('save my big room number', set(ref(db('u1'), 'users/u1/roomHall'), '246810'));
// شارع الشناشيل
const ss1 = { meta: { host: 'u1', name: 'شارع الأصدقاء', at: now }, members: { u1: { n: 'علي', all: 12, on: false, at: now } } };
await ok('make a shanasheel street', set(ref(db('u1'), 'shanStreets/654321'), ss1));
await no('street id must be 6 digits', set(ref(db('u1'), 'shanStreets/abc'), ss1));
await no('street with someone else as host', set(ref(db('u2'), 'shanStreets/754321'), { ...ss1, members: { u2: { n: 'x', all: 0, on: false, at: now } } }));
await no('street name too long', set(ref(db('u1'), 'shanStreets/954321'), { ...ss1, meta: { ...ss1.meta, name: 'x'.repeat(31) } }));
await ok('join a friend street', set(ref(db('u2'), 'shanStreets/654321/members/u2'), { n: 'سارة', all: 70, on: true, at: now }));
await ok('neighbour updates own row', update(ref(db('u2'), 'shanStreets/654321/members/u2'), { all: 71, on: true, at: now }));
await ok('neighbour writes the week bricks', update(ref(db('u2'), 'shanStreets/654321/members/u2'), { w: 20802, wb: 14 }));
await no('week bricks out of range', update(ref(db('u2'), 'shanStreets/654321/members/u2'), { wb: -3 }));
await no('week as text', update(ref(db('u2'), 'shanStreets/654321/members/u2'), { w: 'x' }));
await ok('switch off street notifications', set(ref(db('u2'), 'pushPrefs/u2/shan'), false));
await no('street notifications switch as text', set(ref(db('u2'), 'pushPrefs/u2/shan'), 'off'));
await no('switch off someone else street notifications', set(ref(db('u3'), 'pushPrefs/u2/shan'), false));
await no('write someone else row', set(ref(db('u2'), 'shanStreets/654321/members/u1'), { n: 'x', all: 999, on: true, at: now }));
await no('row with bricks out of range', set(ref(db('u2'), 'shanStreets/654321/members/u2'), { n: 'سارة', all: -1, on: true, at: now }));
await no('row with a text on flag', set(ref(db('u2'), 'shanStreets/654321/members/u2'), { n: 'سارة', all: 1, on: 'yes', at: now }));
await no('row with an extra field', set(ref(db('u2'), 'shanStreets/654321/members/u2'), { n: 'سارة', all: 1, on: true, at: now, x: 1 }));
await no('join a street that is not there', set(ref(db('u2'), 'shanStreets/111111/members/u2'), { n: 'سارة', all: 1, on: true, at: now }));
await no('neighbour renames the street', set(ref(db('u2'), 'shanStreets/654321/meta/name'), 'x'));
await ok('host renames the street', set(ref(db('u1'), 'shanStreets/654321/meta'), { host: 'u1', name: 'شارعنا', at: now }));
await ok('signed student reads a street', get(ref(db('u3'), 'shanStreets/654321')));
await no('guest reads a street', get(ref(db(null), 'shanStreets/654321')));
await no('neighbour takes the street away', set(ref(db('u2'), 'shanStreets/654321'), null));
await ok('third neighbour joins', set(ref(db('u3'), 'shanStreets/654321/members/u3'), { n: 'زيد', all: 0, on: false, at: now }));
await ok('host removes a neighbour', set(ref(db('u1'), 'shanStreets/654321/members/u3'), null));
await ok('neighbour leaves', set(ref(db('u2'), 'shanStreets/654321/members/u2'), null));
await ok('host ends the street', set(ref(db('u1'), 'shanStreets/654321'), null));
await seed('shanStreets/555555', { meta: { host: 'u1', name: 'x', at: now }, members: { u2: { n: 'سارة', all: 1, on: false, at: now } } });
await no('someone outside takes a lived-in street', set(ref(db('u3'), 'shanStreets/555555'), null));
await ok('last neighbour leaves', set(ref(db('u2'), 'shanStreets/555555/members/u2'), null));
await ok('anyone takes an empty street away', set(ref(db('u2'), 'shanStreets/555555'), null));
await ok('room member studies from YouTube (y)', update(ref(db('u2'), 'rmRooms/abc123/members/u2'), { y: true }));
await ok('room member closes the video (y removed)', update(ref(db('u2'), 'rmRooms/abc123/members/u2'), { y: null }));
await no('room member y must be true', update(ref(db('u2'), 'rmRooms/abc123/members/u2'), { y: 'x' }));
await no('room member y for someone else', update(ref(db('u3'), 'rmRooms/abc123/members/u2'), { y: true }));
await no('join with a seat out of range', set(ref(db('u3'), 'rmRooms/abc123/members/u3'), { n: 'x', c: 'lulu', s: 9 }));
await no('join as someone else', set(ref(db('u3'), 'rmRooms/abc123/members/u2'), { n: 'x', c: 'lulu', s: 3 }));
await ok('update own state', update(ref(db('u2'), 'rmRooms/abc123/members/u2'), { st: 'r', m: 5, at: Date.now() }));
await no('minutes out of range', update(ref(db('u2'), 'rmRooms/abc123/members/u2'), { m: 999999 }));
await ok('leave the room', set(ref(db('u2'), 'rmRooms/abc123/members/u2'), null));
await ok('rejoin', set(ref(db('u2'), 'rmRooms/abc123/members/u2'), { n: 'سارة', c: 'mimi', s: 1, st: 's', at: Date.now(), m: 0, j: Date.now() }));
await ok('member reaction event', set(ref(db('u2'), 'rmRooms/abc123/ev/e1'), { u: 'u2', t: 'poke', to: 'u1', at: Date.now() }));
await no('reaction by a non member', set(ref(db('u3'), 'rmRooms/abc123/ev/e2'), { u: 'u3', t: 'poke', at: Date.now() }));
await no('reaction with a made up type', set(ref(db('u2'), 'rmRooms/abc123/ev/e3'), { u: 'u2', t: 'hack', at: Date.now() }));
await no('reaction in someone else name', set(ref(db('u2'), 'rmRooms/abc123/ev/e4'), { u: 'u1', t: 'poke', at: Date.now() }));
await ok('member chat', set(ref(db('u2'), 'rmRooms/abc123/chat/c1'), { u: 'u2', m: 'هلا', at: Date.now() }));
await no('chat by a non member', set(ref(db('u3'), 'rmRooms/abc123/chat/c2'), { u: 'u3', m: 'هلا', at: Date.now() }));
await no('chat too long', set(ref(db('u2'), 'rmRooms/abc123/chat/c3'), { u: 'u2', m: 'x'.repeat(200), at: Date.now() }));
await ok('host starts the timer', update(ref(db('u1'), 'rmRooms/abc123/meta'), { pm: { k: 'f', e: Date.now() + 1500000 } }));
await no('member starts the timer', update(ref(db('u2'), 'rmRooms/abc123/meta'), { pm: { k: 'f', e: 1 } }));
await no('timer with a bad phase', update(ref(db('u1'), 'rmRooms/abc123/meta'), { pm: { k: 'x', e: 1 } }));
await ok('host kicks', set(ref(db('u1'), 'rmRooms/abc123/kicked/u3'), true));
await no('member kicks', set(ref(db('u2'), 'rmRooms/abc123/kicked/u1'), true));
await no('kicked student joins', set(ref(db('u3'), 'rmRooms/abc123/members/u3'), { n: 'x', c: 'lulu', s: 2 }));
await ok('invite a friend', set(ref(db('u1'), 'rmInvites/u3/abc123'), { from: 'u1', fn: 'علي', t: 'غرفة', at: Date.now() }));
await no('invite in someone else name', set(ref(db('u2'), 'rmInvites/u3/abc123'), { from: 'u1', fn: 'x', t: 'x', at: 1 }));
await ok('read own invites', get(ref(db('u3'), 'rmInvites/u3')));
await no('read others invites', get(ref(db('u2'), 'rmInvites/u3')));
await ok('own room minutes', set(ref(db('u1'), 'rmMe/u1'), { min: 120, c: 'rio' }));
await no('room minutes of someone else', set(ref(db('u2'), 'rmMe/u1'), { min: 1 }));
await no('negative minutes', set(ref(db('u1'), 'rmMe/u1'), { min: -5 }));
await no('non member closes the room', set(ref(db('u3'), 'rmRooms/abc123'), null));
await ok('host closes the room', set(ref(db('u1'), 'rmRooms/abc123'), null));
await ok('own money notebook', set(ref(db('u1'), 'userMoney/u1'), '{"v":1}'));
await ok('read own money notebook', get(ref(db('u1'), 'userMoney/u1')));
await no('read someone else money notebook', get(ref(db('u2'), 'userMoney/u1')));
await no('write someone else money notebook', set(ref(db('u2'), 'userMoney/u1'), 'x'));
await no('money notebook not a string', set(ref(db('u1'), 'userMoney/u1'), { a: 1 }));
await ok('own open chat', set(ref(db('u1'), 'chatNow/u1'), { c: 'u2', at: Date.now() }));
await ok('chat partner reads open chat', get(ref(db('u2'), 'chatNow/u1')));
await no('third person reads open chat', get(ref(db('u3'), 'chatNow/u1')));
await no('open chat for someone else', set(ref(db('u2'), 'chatNow/u1'), { c: 'u2', at: 1 }));
await ok('directory photo address', set(ref(db('u1'), 'pub/u1'), { n: 'علي', s: '12345', g: 'بغداد', p: 'https://firebasestorage.googleapis.com/v0/b/x/o/avatars%2Fu1.jpg?alt=media&token=abc' }));
await no('directory photo that is not https', set(ref(db('u1'), 'pub/u1'), { n: 'علي', p: 'javascript:alert(1)' }));
await no('directory photo too long', set(ref(db('u1'), 'pub/u1'), { n: 'علي', p: 'https://' + 'a'.repeat(700) }));
await no('directory entry for someone else', set(ref(db('u2'), 'pub/u1'), { n: 'x' }));
await ok('students read the directory', get(ref(db('u2'), 'pub')));
await no('guests read the directory', get(ref(db(null), 'pub')));
await ok('claim own number', set(ref(db('u1'), 'numIndex/12345'), 'u1'));
await no('take a claimed number', set(ref(db('u2'), 'numIndex/12345'), 'u2'));
await no('claim a number for someone else', set(ref(db('u2'), 'numIndex/55555'), 'u1'));
await ok('look up a number', get(ref(db('u2'), 'numIndex/12345')));

// new user
await ok('new user profile', update(ref(db('n1'), 'users/n1'), { fullName: 'a', points: 0, balance: 0 }));
await no('new user with points', update(ref(db('n2'), 'users/n2'), { fullName: 'a', points: 5000 }));
await no('new user with balance', update(ref(db('n3'), 'users/n3'), { balance: 50 }));
await ok('leaderboard 0', update(ref(db('n1'), 'leaderboard/n1'), { name: 'a', points: 0 }));

// points
await seed('users/u1', { points: 100, balance: 5, pAt: 0 });
await seed('users/u2', { points: 1000, balance: 1, pAt: 0 });
await seed('users/u3', { points: 6000, balance: 0 });
await ok('earn 150', U('u1', { 'users/u1/points': 250, 'users/u1/pAt': now, 'leaderboard/u1/points': 250, 'users/u1/pw': { '.sv': 'timestamp' }, 'users/u1/pn': 150 }));
await no('earn again too soon', U('u1', { 'users/u1/points': 300, 'users/u1/pAt': now + 5000, 'users/u1/pn': 200 }));
await no('pAt in the future', U('u1', { 'users/u1/points': 300, 'users/u1/pAt': now + 60000 }));
await no('earn 300 at once', U('u1', { 'users/u1/points': 550, 'users/u1/pAt': now + 20000 }));
await no('earn without pAt', set(ref(db('u1'), 'users/u1/points'), 260));
await no('pAt moved back', set(ref(db('u1'), 'users/u1/pAt'), 1));
await no('delete points', set(ref(db('u1'), 'users/u1/points'), null));
await no('leaderboard wrong points', set(ref(db('u1'), 'leaderboard/u1/points'), 99999));
await ok('leaderboard matching points', set(ref(db('u1'), 'leaderboard/u1/points'), 250));
await no('teachers channel: a student cannot add one', set(ref(db('u1'), 'ytChannels/c1'), { id: 'UCabcdefghijklmnopqrstuv', n: 'x' }));
await no('exam: a student cannot publish one', set(ref(db('u1'), 'exams/e1'), { t: 'x' }));
await ok('exams are public to read', get(ref(db('u1'), 'exams')));
await no('exam file: a student cannot write a piece', set(ref(db('u1'), 'examFiles/e1/0'), 'abc'));
await ok('exam file pieces are public to read', get(ref(db('u1'), 'examFiles/e1')));
await no('exam source text is not readable by a student', get(ref(db('u1'), 'examSrc/e1')));
await ok('admin writes exam, file piece and source', Promise.all([set(ref(db('adm'), 'exams/e1'), { t: 'x' }), set(ref(db('adm'), 'examFiles/e1/0'), 'abc'), set(ref(db('adm'), 'examSrc/e1/0'), 'text')]));
await ok('admin reads exam source', get(ref(db('adm'), 'examSrc/e1')));
await ok('push prefs: own write', set(ref(db('u1'), 'pushPrefs/u1'), { msg: false }));
await no('push prefs: not for another student', set(ref(db('u2'), 'pushPrefs/u1'), { msg: false }));
await no('push prefs: only known switches', set(ref(db('u1'), 'pushPrefs/u1/zzz'), false));
await no('push prefs: only booleans', set(ref(db('u1'), 'pushPrefs/u1/call'), 'x'));
await ok('push prefs: mute a friend', set(ref(db('u1'), 'pushPrefs/u1/mu/u2'), true));
await no('push prefs: mute value must be true', set(ref(db('u1'), 'pushPrefs/u1/mu/u2'), false));
await no('push prefs: mute for another student', set(ref(db('u2'), 'pushPrefs/u1/mu/u3'), true));
await ok('push prefs: quiet hours', set(ref(db('u1'), 'pushPrefs/u1/qh'), { f: 22, t: 7 }));
await no('push prefs: quiet hours out of range', set(ref(db('u1'), 'pushPrefs/u1/qh'), { f: 25, t: 7 }));
await no('push prefs: quiet hours need both', set(ref(db('u1'), 'pushPrefs/u1/qh'), { f: 22 }));
await ok('push prefs: a signed-in student (the server) can read', get(ref(db('u2'), 'pushPrefs/u1/msg')));
await no('push prefs: not public', get(ref(db(), 'pushPrefs/u1')));
await ok('teachers channels are public to read', get(ref(db('u1'), 'ytChannels')));
await ok('study minutes week and season', U('u1', { 'leaderboard/u1/wm/2026-10-03': 90, 'leaderboard/u1/sm/2026-10': 90, 'leaderboard/u1/wt': { '.sv': 'timestamp' } }));
await no('study minutes jump', set(ref(db('u1'), 'leaderboard/u1/wm/2026-10-03'), 1000));
await no('an old app still cannot add 300+ at once', set(ref(db('u1'), 'leaderboard/u1/wm/2026-10-03'), 400));
await seed('leaderboard/u1/wt', now - 3 * 3600000);
await ok('study minutes grow', U('u1', { 'leaderboard/u1/wm/2026-10-03': 200, 'leaderboard/u1/wt': { '.sv': 'timestamp' } }));
await no('study minutes bad key', set(ref(db('u1'), 'leaderboard/u1/wm/xyz'), 5));
await no('study minutes of someone else', set(ref(db('u2'), 'leaderboard/u1/wm/2026-10-03'), 210));
await no('study minutes negative', set(ref(db('u1'), 'leaderboard/u1/sm/2026-10'), -5));
await ok('spend points', runTransaction(ref(db('u1'), 'users/u1/points'), (c) => (c === null ? 0 : c - 50)));
await no('other user writes my points', set(ref(db('u2'), 'users/u1/points'), 0));
await no('points negative', set(ref(db('u1'), 'users/u1/points'), -5));
await ok('profile field', update(ref(db('u1'), 'users/u1'), { fullName: 'Ali', grades: { a: 1 } }));
await no('profile of someone else', update(ref(db('u2'), 'users/u1'), { fullName: 'x' }));

// balance
await no('raise balance', set(ref(db('u1'), 'users/u1/balance'), 50));
await ok('withdraw', set(ref(db('u1'), 'users/u1/balance'), 4));
await seed('topupCodes/ABCD1', { value: 13250, used: false });
await no('guest reads a code', get(ref(db(null), 'topupCodes/ABCD1')));
await no('student lists codes', get(ref(db('u1'), 'topupCodes')));
await no('top-up too much', U('u1', { 'topupCodes/ABCD1/used': true, 'topupCodes/ABCD1/usedBy': 'u1', 'topupCodes/ABCD1/usedAt': now, 'users/u1/balance': 20, 'users/u1/bt': 'ABCD1' }));
await no('top-up without marking used', U('u1', { 'users/u1/balance': 14, 'users/u1/bt': 'ABCD1' }));
await ok('top-up', U('u1', { 'topupCodes/ABCD1/used': true, 'topupCodes/ABCD1/usedBy': 'u1', 'topupCodes/ABCD1/usedAt': now, 'users/u1/balance': 14, 'users/u1/bt': 'ABCD1' }));
await no('top-up same code again', U('u2', { 'topupCodes/ABCD1/used': true, 'topupCodes/ABCD1/usedBy': 'u2', 'users/u2/balance': 11, 'users/u2/bt': 'ABCD1' }));
await no('re-credit with old bt', U('u1', { 'users/u1/balance': 24 }));
await no('free the code again', set(ref(db('u1'), 'topupCodes/ABCD1/used'), false));
// points codes
await seed('users/u9', { points: 100, balance: 0, pAt: 0 });
await seed('pointCodes/PT-ABC1', { points: 500, used: false });
await no('guest reads a points code', get(ref(db(null), 'pointCodes/PT-ABC1')));
await no('student lists points codes', get(ref(db('u1'), 'pointCodes')));
await ok('student reads one points code', get(ref(db('u1'), 'pointCodes/PT-ABC1')));
await no('student makes a points code', set(ref(db('u1'), 'pointCodes/PT-NEW1'), { points: 500, used: false }));
await ok('admin makes a points code', set(ref(db('adm'), 'pointCodes/PT-NEW1'), { points: 500, used: false }));
await no('points code with a bad value', set(ref(db('adm'), 'pointCodes/PT-BAD1'), { points: 0, used: false }));
await no('points code with junk fields', set(ref(db('adm'), 'pointCodes/PT-BAD2'), { points: 5, used: false, x: 1 }));
await no('points code too much', U('u9', { 'pointCodes/PT-ABC1/used': true, 'pointCodes/PT-ABC1/usedBy': 'u9', 'users/u9/points': 700, 'users/u9/pc': 'pointCodes/PT-ABC1' }));
await no('points code for someone else', U('u9', { 'pointCodes/PT-ABC1/used': true, 'pointCodes/PT-ABC1/usedBy': 'u2', 'users/u9/points': 600, 'users/u9/pc': 'pointCodes/PT-ABC1' }));
await no('points raised without marking the code', U('u9', { 'users/u9/points': 600, 'users/u9/pc': 'pointCodes/PT-ABC1' }));
await no('points code value changed on use', U('u9', { 'pointCodes/PT-ABC1/used': true, 'pointCodes/PT-ABC1/usedBy': 'u9', 'pointCodes/PT-ABC1/points': 9000, 'users/u9/points': 5100, 'users/u9/pc': 'pointCodes/PT-ABC1' }));
await ok('points code', U('u9', { 'pointCodes/PT-ABC1/used': true, 'pointCodes/PT-ABC1/usedBy': 'u9', 'pointCodes/PT-ABC1/usedAt': now, 'users/u9/points': 600, 'users/u9/pc': 'pointCodes/PT-ABC1', 'leaderboard/u9/points': 600 }));
await no('points code used twice', U('u2', { 'pointCodes/PT-ABC1/used': true, 'pointCodes/PT-ABC1/usedBy': 'u2', 'users/u2/points': 1500, 'users/u2/pc': 'pointCodes/PT-ABC1' }));
await no('free the points code again', set(ref(db('u9'), 'pointCodes/PT-ABC1/used'), false));
await no('same points again without a new code', U('u9', { 'users/u9/points': 1100, 'users/u9/pc': 'pointCodes/PT-ABC1' }));
// weekly prizes
await seed('users/u8', { points: 100, balance: 0, pAt: 0 });
await seed('prizeClaims/u8/2026-10-03', { pts: 300, rank: 2, c: false });
await ok('winners are public', get(ref(db(null), 'weeklyPrizes')));
await no('student writes the winners', set(ref(db('u8'), 'weeklyPrizes/2026-10-03'), { winners: [] }));
await ok('admin writes the winners', set(ref(db('adm'), 'weeklyPrizes/2026-10-03'), { winners: [{ uid: 'u8', n: 'x', min: 500, rank: 2, pts: 300 }] }));
await ok('admin writes a prize claim', set(ref(db('adm'), 'prizeClaims/u7/2026-10-03'), { pts: 500, rank: 1, c: false, at: now }));
await no('student makes their own prize', set(ref(db('u8'), 'prizeClaims/u8/2026-10-10'), { pts: 5000, rank: 1, c: false }));
await no('a prize is private', get(ref(db('u1'), 'prizeClaims/u8')));
await ok('own prize can be read', get(ref(db('u8'), 'prizeClaims/u8/2026-10-03')));
await no('prize claim too much', U('u8', { 'prizeClaims/u8/2026-10-03/c': true, 'users/u8/points': 600, 'users/u8/pc': 'prizeClaims/u8/2026-10-03' }));
await no('prize claimed by someone else', U('u1', { 'prizeClaims/u8/2026-10-03/c': true, 'users/u1/points': 400, 'users/u1/pc': 'prizeClaims/u8/2026-10-03' }));
await no('prize points without marking it claimed', U('u8', { 'users/u8/points': 400, 'users/u8/pc': 'prizeClaims/u8/2026-10-03' }));
await no('prize value changed on claim', U('u8', { 'prizeClaims/u8/2026-10-03/c': true, 'prizeClaims/u8/2026-10-03/pts': 9000, 'users/u8/points': 5000, 'users/u8/pc': 'prizeClaims/u8/2026-10-03' }));
await ok('prize claim', U('u8', { 'prizeClaims/u8/2026-10-03/c': true, 'users/u8/points': 400, 'users/u8/pc': 'prizeClaims/u8/2026-10-03', 'leaderboard/u8/points': 400 }));
await no('prize claimed twice', U('u8', { 'prizeClaims/u8/2026-10-03/c': true, 'users/u8/points': 700, 'users/u8/pc': 'prizeClaims/u8/2026-10-03' }));
await no('unclaim the prize', set(ref(db('u8'), 'prizeClaims/u8/2026-10-03/c'), false));
await no('push schedule is private', get(ref(db('u1'), 'pushSchedule')));
await ok('admin writes the push schedule', set(ref(db('adm'), 'pushSchedule/1'), { title: 'x', at: now, ids: ['a'] }));
await ok('admin reads the push schedule', get(ref(db('adm'), 'pushSchedule')));
await no('student writes the push schedule', set(ref(db('u1'), 'pushSchedule/2'), { title: 'x' }));

// transfer u1 -> u2
const tr = 'tr_1_1';
await no('transfer without paying', U('u1', { [`incoming/u2/${tr}`]: { from: 'u1', name: 'A', amount: 3, at: now, claimed: false }, 'users/u1/bs': tr }));
await no('transfer paying less', U('u1', { 'users/u1/balance': 13, 'users/u1/bs': tr, [`incoming/u2/${tr}`]: { from: 'u1', name: 'A', amount: 3, at: now, claimed: false } }));
await no('two incoming for one payment', U('u1', { 'users/u1/balance': 11, 'users/u1/bs': tr, [`incoming/u2/${tr}`]: { from: 'u1', amount: 3, at: now, claimed: false }, 'incoming/u2/tr_1_2': { from: 'u1', amount: 3, at: now, claimed: false } }));
await no('incoming pretending another sender', U('u1', { 'users/u1/balance': 11, 'users/u1/bs': tr, [`incoming/u2/${tr}`]: { from: 'u3', amount: 3, at: now, claimed: false } }));
await ok('transfer', U('u1', { 'users/u1/balance': 11, 'users/u1/bs': tr, [`incoming/u2/${tr}`]: { from: 'u1', name: 'A', amount: 3, at: now, claimed: false }, [`transfers/${tr}`]: { from: 'u1', to: 'u2', amount: 3, createdAt: now } }));
await no('u3 reads u2 incoming', get(ref(db('u3'), 'incoming/u2')));
await no('claim too much', U('u2', { [`incoming/u2/${tr}/claimed`]: true, 'users/u2/balance': 10, 'users/u2/bi': tr }));
await ok('claim transfer', U('u2', { [`incoming/u2/${tr}/claimed`]: true, 'users/u2/balance': 4, 'users/u2/bi': tr }));
await no('claim transfer twice', U('u2', { [`incoming/u2/${tr}/claimed`]: true, 'users/u2/balance': 7, 'users/u2/bi': tr }));
await no('unclaim', set(ref(db('u2'), `incoming/u2/${tr}/claimed`), false));

// redeem points -> balance
await no('redeem without ps', U('u3', { 'users/u3/points': 1000, 'users/u3/balance': 0.38 }));
await no('redeem too much money', U('u3', { 'users/u3/points': 1000, 'users/u3/balance': 1, 'users/u3/ps': 'r:1' }));
await no('free cents', U('u3', { 'users/u3/points': 6000, 'users/u3/balance': 0.01, 'users/u3/ps': 'r:2' }));
await ok('redeem 5000', U('u3', { 'users/u3/points': 1000, 'leaderboard/u3/points': 1000, 'users/u3/balance': 0.38, 'users/u3/ps': 'r:3' }));

// the points value is the admin's shop/rate (points per dinar); the redeem rule follows it
await seed('users/r1', { points: 6000, balance: 0 });
await seed('users/r2', { points: 6000, balance: 0 });
await seed('shop/rate', 20);
await no('rate 20: 5000 points are only 250 IQD, not 500', U('r1', { 'users/r1/points': 1000, 'leaderboard/r1/points': 1000, 'users/r1/balance': 0.38, 'users/r1/ps': 'r:1' }));
await ok('rate 20: 5000 points for 250 IQD', U('r1', { 'users/r1/points': 1000, 'leaderboard/r1/points': 1000, 'users/r1/balance': 0.19, 'users/r1/ps': 'r:2' }));
await seed('shop/rate', 5);
await ok('rate 5: 5000 points are 1000 IQD', U('r2', { 'users/r2/points': 1000, 'leaderboard/r2/points': 1000, 'users/r2/balance': 0.75, 'users/r2/ps': 'r:3' }));
await seed('shop/rate', null);

// ---- diamonds: codes, exchange from points, the verification and the special ID bought with them
await seed('users/g1', { points: 20000, balance: 0, gems: 100, studentNumber: '40404' });
await seed('users/g2', { points: 20000, balance: 0, gems: 0, studentNumber: '50505' });
await seed('numIndex/40404', 'g1');
await seed('numIndex/50505', 'g2');
await seed('gemShop/cfg', { rate: 3000, verify: 30, vdays: 30, idp: { 3: 50, 4: 30, 5: 20, 6: 10, 7: 5, 8: 3 } });
await seed('gemCodes/GM-TEST-0001', { gems: 5, used: false });
await no('raise my diamonds for nothing', U('g2', { 'users/g2/gems': 50 }));
await no('exchange without the points paid', U('g2', { 'users/g2/gems': 2, 'users/g2/ps': 'x:1' }));
await no('exchange paying too little', U('g2', { 'users/g2/gems': 3, 'users/g2/points': 14000, 'leaderboard/g2/points': 14000, 'users/g2/ps': 'x:2' }));
await no('exchange 6000 points for 2 diamonds', U('g2', { 'users/g2/gems': 2, 'users/g2/points': 14000, 'leaderboard/g2/points': 14000, 'users/g2/ps': 'x:3' }));
await ok('redeem a diamond code', U('g2', { 'gemCodes/GM-TEST-0001/used': true, 'gemCodes/GM-TEST-0001/usedBy': 'g2', 'gemCodes/GM-TEST-0001/usedAt': now, 'users/g2/gems': 5, 'users/g2/gc': 'gemCodes/GM-TEST-0001' }));
await no('redeem the same code again', U('g1', { 'gemCodes/GM-TEST-0001/used': true, 'gemCodes/GM-TEST-0001/usedBy': 'g1', 'users/g1/gems': 105, 'users/g1/gc': 'gemCodes/GM-TEST-0001' }));
await no('a student makes a diamond code', set(ref(db('g1'), 'gemCodes/GM-FAKE-0002'), { gems: 999, used: false }));
await ok('the panel makes a diamond code', set(ref(db('adm'), 'gemCodes/GM-REAL-0003'), { gems: 10, used: false }));
await ok('anyone reads the prices', get(ref(db('g1'), 'gemShop/cfg')));
await no('a student changes the prices', set(ref(db('g1'), 'gemShop/cfg/verify'), 0));
const vend = (d) => now + d * 86400000;
await no('verified without paying', set(ref(db('g1'), 'verified/g1'), { at: now, name: 'g', until: vend(30) }));
await no('verified for someone else', U('g1', { 'verified/g2': { at: now, name: 'g', until: vend(30) }, 'users/g1/gems': 70 }));
await no('verified for 90 days at the price of 30', U('g1', { 'verified/g1': { at: now, name: 'g', until: vend(90) }, 'users/g1/gems': 70 }));
await no('verified, paying less than the price', U('g1', { 'verified/g1': { at: now, name: 'g', until: vend(30) }, 'users/g1/gems': 80 }));
await no('verified with no end date', U('g1', { 'verified/g1': { at: now, name: 'g' }, 'users/g1/gems': 70 }));
await ok('buy 30 days of verification', U('g1', { 'verified/g1': { at: now, name: 'g', until: vend(30) }, 'users/g1/gems': 70 }));
await ok('renew before it ends: the days are added', U('g1', { 'verified/g1': { at: now, name: 'g', until: vend(60) }, 'users/g1/gems': 40 }));
await no('renew adding 90 days', U('g1', { 'verified/g1': { at: now, name: 'g', until: vend(150) }, 'users/g1/gems': 10 }));
await ok('the panel verifies someone for good', set(ref(db('adm'), 'verified/g2'), { at: now, name: 'g2' }));
await no('a student overwrites a permanent verification', U('g2', { 'verified/g2': { at: now, name: 'g', until: vend(30) }, 'users/g2/gems': 0 }));
await ok('anyone reads who is verified', get(ref(db(null), 'verified')));
await ok('the panel removes a verification', set(ref(db('adm'), 'verified/g1'), null));
await seed('users/g3', { points: 0, balance: 0, gems: 600, studentNumber: '60606' });
await seed('numIndex/60606', 'g3');
await seed('pub/g3', { n: 'g3', s: '60606' });
await no('take a short number without paying', U('g3', { 'numIndex/777': 'g3', 'users/g3/studentNumber': '777' }));
await no('take a number paying too little', U('g3', { 'numIndex/777': 'g3', 'users/g3/studentNumber': '777', 'users/g3/gems': 570 }));
await no('take a number for someone else', U('g3', { 'numIndex/888': 'g1', 'users/g3/gems': 500 }));
await ok('buy the number 777', U('g3', { 'numIndex/777': 'g3', 'numIndex/60606': null, 'users/g3/studentNumber': '777', 'pub/g3/s': '777', 'users/g3/gems': 550 }));
await no('somebody else takes 777', U('g2', { 'numIndex/777': 'g2', 'users/g2/studentNumber': '777', 'users/g2/gems': 0 }));
await no('a number of 9 digits is not for sale', U('g3', { 'numIndex/123456789': 'g3', 'users/g3/studentNumber': '123456789', 'users/g3/gems': 540 }));
await ok('keep my number (the same claim again)', set(ref(db('g3'), 'numIndex/777'), 'g3'));
await ok('a purchase is logged', set(ref(db('g3'), 'gemLog/g3/p1'), { k: 'id', g: 50, at: now, x: '777' }));
await no('a purchase is logged for someone else', set(ref(db('g3'), 'gemLog/g1/p2'), { k: 'id', g: 50, at: now }));

// ---- the wallet as a paid feature (gemShop/cfg/wallet = price in diamonds)
await seed('users/w1', { points: 20000, balance: 0, gems: 40, studentNumber: '70707' });
await seed('users/w2', { points: 20000, balance: 5, gems: 0, studentNumber: '80808' });
await seed('topupCodes/WL-TEST-0001', { value: 1325, used: false });
await ok('no wallet price: a top-up works as before', U('w1', { 'topupCodes/WL-TEST-0001/used': true, 'topupCodes/WL-TEST-0001/usedBy': 'w1', 'users/w1/balance': 1, 'users/w1/bt': 'WL-TEST-0001' }));
await seed('users/w1/balance', 0);
await seed('topupCodes/WL-TEST-0001', { value: 1325, used: false });
await seed('gemShop/cfg/wallet', 25);
await no('wallet price set: a top-up before activation', U('w1', { 'topupCodes/WL-TEST-0001/used': true, 'topupCodes/WL-TEST-0001/usedBy': 'w1', 'users/w1/balance': 1, 'users/w1/bt': 'WL-TEST-0001' }));
await no('activate without paying', set(ref(db('w1'), 'users/w1/wa'), now));
await no('activate paying less than the price', U('w1', { 'users/w1/wa': now, 'users/w1/gems': 30 }));
await no('activate for someone else', U('w1', { 'users/w2/wa': now, 'users/w1/gems': 15 }));
await ok('activate the wallet with 25 diamonds', U('w1', { 'users/w1/wa': now, 'users/w1/gems': 15, 'gemLog/w1/wl1': { k: 'wallet', g: 25, at: now } }));
await no('activate a second time', U('w1', { 'users/w1/wa': now + 1, 'users/w1/gems': 0 }));
await ok('after activation a top-up works', U('w1', { 'topupCodes/WL-TEST-0001/used': true, 'topupCodes/WL-TEST-0001/usedBy': 'w1', 'users/w1/balance': 1, 'users/w1/bt': 'WL-TEST-0001' }));
await seed('topupCodes/WL-TEST-0002', { value: 1325, used: false });
await ok('a student who already has a balance keeps using it', U('w2', { 'topupCodes/WL-TEST-0002/used': true, 'topupCodes/WL-TEST-0002/usedBy': 'w2', 'users/w2/balance': 6, 'users/w2/bt': 'WL-TEST-0002' }));
await ok('the panel can activate a wallet for free', set(ref(db('adm'), 'users/w2/wa'), now));
await seed('gemShop/cfg/wallet', null);

// ---- Premium: bought with diamonds (premCfg = price + days), doubles the points, and the tamper log
await seed('users/p1', { points: 1000, balance: 0, gems: 300, pAt: 0, studentNumber: '91919' });
await seed('users/p2', { points: 1000, balance: 0, gems: 0, pAt: 0, studentNumber: '92929' });
await seed('premCfg', { price: 100, days: 30 });
const pend = (d) => now + d * 86400000;
await no('premium without paying', set(ref(db('p1'), 'premium/p1'), { at: now, until: pend(30) }));
await no('premium for someone else', U('p1', { 'premium/p2': { at: now, until: pend(30) }, 'users/p1/gems': 200 }));
await no('premium paying less than the price', U('p1', { 'premium/p1': { at: now, until: pend(30) }, 'users/p1/gems': 220 }));
await no('premium for 90 days at the price of 30', U('p1', { 'premium/p1': { at: now, until: pend(90) }, 'users/p1/gems': 200 }));
await no('premium with no end date', U('p1', { 'premium/p1': { at: now }, 'users/p1/gems': 200 }));
await ok('buy 30 days of premium', U('p1', { 'premium/p1': { at: now, until: pend(30) }, 'users/p1/gems': 200, 'gemLog/p1/pm1': { k: 'prem', g: 100, at: now } }));
await ok('renew: the days are added to what is left', U('p1', { 'premium/p1': { at: now, until: pend(60) }, 'users/p1/gems': 100 }));
await no('renew adding 90 days', U('p1', { 'premium/p1': { at: now, until: pend(150) }, 'users/p1/gems': 0 }));
await ok('anyone signed in can see who is premium (the server reads it)', get(ref(db('p2'), 'premium/p1')));
await no('nobody signed in cannot', get(ref(db(null), 'premium/p1')));
await ok('the panel grants premium for good', set(ref(db('adm'), 'premium/p2'), { at: now }));
await no('a student overwrites a permanent premium', U('p2', { 'premium/p2': { at: now, until: pend(30) }, 'users/p2/gems': 0 }));
await ok('the panel removes premium', set(ref(db('adm'), 'premium/p2'), null));
await no('a student changes the premium prices', set(ref(db('p1'), 'premCfg/price'), 1));
await ok('anyone reads the premium prices', get(ref(db(null), 'premCfg')));
await ok('the panel sets the premium prices', set(ref(db('adm'), 'premCfg/price'), 80));
await seed('premCfg/price', 100);
// points: doubled for premium only
await no('a normal student earns 400 in one go', U('p2', { 'users/p2/points': 1400, 'users/p2/pAt': now - 1000 }));
await ok('a normal student earns 200', U('p2', { 'users/p2/points': 1200, 'users/p2/pAt': now - 1000, 'users/p2/pw': { '.sv': 'timestamp' }, 'users/p2/pn': 200 }));
await ok('a premium student earns 400 in one go', U('p1', { 'users/p1/points': 1400, 'users/p1/pAt': now - 1000, 'users/p1/pw': { '.sv': 'timestamp' }, 'users/p1/pn': 400 }));
await no('a premium student earns 700 in one go', U('p1', { 'users/p1/points': 2100, 'users/p1/pAt': now + 5000 }));
await seed('premium/p1', { at: now, until: now - 1000 });
await no('an ended premium earns no more than a normal student', U('p1', { 'users/p1/points': 1800, 'users/p1/pAt': now + 5000 }));
// tamper log
const TS0 = { '.sv': 'timestamp' };
const tm = (u, k) => ({ u, k, at: TS0, d: 'x' });
await ok('a tampered app reports itself', U('p2', { 'tamper/t1': tm('p2', 'denied_write'), 'tamperLast/p2': TS0 }));
await no('a report for someone else', U('p2', { 'tamper/t2': tm('p1', 'denied_write'), 'tamperLast/p2': TS0 }));
await no('a report without the rate marker', set(ref(db('p1'), 'tamper/t3'), tm('p1', 'x_kind')));
await no('a report with a wrong kind', U('p1', { 'tamper/t4': tm('p1', 'BAD KIND'), 'tamperLast/p1': TS0 }));
await no('a student reads the reports', get(ref(db('p2'), 'tamper')));
await no('a student deletes a report', set(ref(db('p2'), 'tamper/t1'), null));
await ok('the panel reads the reports', get(ref(db('adm'), 'tamper')));
await ok('the panel deletes a report', set(ref(db('adm'), 'tamper/t1'), null));

// ---- study rooms: more seats, a password room, a pinned lesson video (free for every host)
await seed('premium/pp1', { at: now, until: now + 86400000 });
const HA = 'a'.repeat(64), HB = 'b'.repeat(64);
const rmk = (host, extra) => ({ meta: Object.assign({ host, title: 'غرفة', at: now }, extra || {}), members: { [host]: { n: 'H', j: now } } });
await ok('any host asks for 30 seats', set(ref(db('pn'), 'ytRooms/rn1'), rmk('pn', { cap: 30 })));
await ok('any host makes a password room', U('pn', { 'ytRooms/rn2': rmk('pn', { pv: true }), 'ytRoomPw/rn2': HA }));
await ok('a normal host may ask for 12 seats', set(ref(db('pn'), 'ytRooms/rn3'), rmk('pn', { cap: 12 })));
await ok('a premium host asks for 30 seats', set(ref(db('pp1'), 'ytRooms/rp0'), rmk('pp1', { cap: 30 })));
await no('more than 40 seats', set(ref(db('pp1'), 'ytRooms/rp9'), rmk('pp1', { cap: 41 })));
await no('a password room needs the password hash', set(ref(db('pp1'), 'ytRooms/rp8'), rmk('pp1', { pv: true })));
await ok('a premium host makes a password room', U('pp1', { 'ytRooms/rp1': rmk('pp1', { pv: true, cap: 20 }), 'ytRoomPw/rp1': HA }));
await no('the hash must be hex', U('pp1', { 'ytRooms/rp7': rmk('pp1', { pv: true }), 'ytRoomPw/rp7': 'secret' }));
await no('a stranger reads the room password', get(ref(db('pj'), 'ytRoomPw/rp1')));
await ok('a member reads the room password', get(ref(db('pp1'), 'ytRoomPw/rp1')));
await no('join a password room with no proof', set(ref(db('pj'), 'ytRooms/rp1/members/pj'), { n: 'J', j: now }));
await no('join with a wrong proof', U('pj', { 'ytRooms/rp1/members/pj': { n: 'J', j: now }, 'ytRoomJoin/rp1/pj': HB }));
await no('a proof written for someone else', set(ref(db('pj'), 'ytRoomJoin/rp1/pk'), HA));
await ok('join with the right proof', U('pj', { 'ytRooms/rp1/members/pj': { n: 'J', j: now }, 'ytRoomJoin/rp1/pj': HA }));
await ok('clear my proof', set(ref(db('pj'), 'ytRoomJoin/rp1/pj'), null));
await ok('a member stays in without the proof (updates his entry)', set(ref(db('pj'), 'ytRooms/rp1/members/pj'), { n: 'J2', j: now }));
await ok('leave the room', set(ref(db('pj'), 'ytRooms/rp1/members/pj'), null));
await no('a normal student sets a password on a room that is not his', set(ref(db('pn'), 'ytRoomPw/rp0'), HA));
await no('a normal student changes the room hash', set(ref(db('pn'), 'ytRoomPw/rp1'), HB));
await ok('a normal room is still open to join', set(ref(db('pj'), 'ytRooms/rn3/members/pj'), { n: 'J', j: now }));
await ok('the premium host pins a lesson video', set(ref(db('pp1'), 'ytRooms/rp1/meta/pin'), { v: 'dQw4w9WgXcQ', t: 'الدرس' }));
await no('a bad pinned video id', set(ref(db('pp1'), 'ytRooms/rp1/meta/pin'), { v: 'x'.repeat(30), t: 'x' }));
await ok('any host pins a video', set(ref(db('pn'), 'ytRooms/rn3/meta/pin'), { v: 'dQw4w9WgXcQ', t: 'الدرس' }));
await no('a member who is not the host pins a video', set(ref(db('pj'), 'ytRooms/rn3/meta/pin'), { v: 'dQw4w9WgXcQ', t: 'x' }));
await ok('the premium host unpins', set(ref(db('pp1'), 'ytRooms/rp1/meta/pin'), null));
await ok('the host removes the room and its password', U('pp1', { 'ytRooms/rp1': null, 'ytRoomPw/rp1': null }));

// auction
await seed('auction/current', { id: 'A1', endsAt: now + 3600000, title: 'x' });
await seed('users/b1', { points: 1000, balance: 0 });
await seed('users/b2', { points: 1000, balance: 0 });
const top = (u, amount) => ({ uid: u, name: u, num: '1', amount, at: now });
await no('bid without paying', U('b1', { 'auctionBids/A1/top': top('b1', 100), 'users/b1/ps': 'a:A1:100' }));
await no('bid paying without ps', U('b1', { 'auctionBids/A1/top': top('b1', 100), 'users/b1/points': 900 }));
await ok('first bid', U('b1', { 'auctionBids/A1/top': top('b1', 100), 'users/b1/points': 900, 'users/b1/ps': 'a:A1:100' }));
await no('outbid without refund', U('b2', { 'auctionBids/A1/top': top('b2', 150), 'users/b2/points': 850, 'users/b2/ps': 'a:A1:150' }));
await no('outbid lower', U('b2', { 'auctionBids/A1/top': top('b2', 90), 'users/b2/points': 910, 'users/b2/ps': 'a:A1:90', 'auctionBids/A1/refunds/b1/100': { amount: 100, at: now } }));
await no('fake refund bigger', U('b2', { 'auctionBids/A1/top': top('b2', 150), 'users/b2/points': 850, 'users/b2/ps': 'a:A1:150', 'auctionBids/A1/refunds/b1/100': { amount: 500, at: now } }));
await ok('outbid', U('b2', { 'auctionBids/A1/top': top('b2', 150), 'users/b2/points': 850, 'users/b2/ps': 'a:A1:150', 'auctionBids/A1/refunds/b1/100': { amount: 100, at: now } }));
await no('refund claim by someone else', U('b2', { 'auctionBids/A1/refunds/b1/100/c': true, 'users/b2/points': 950, 'users/b2/pc': 'auctionBids/A1/refunds/b1/100' }));
await no('refund claim too much', U('b1', { 'auctionBids/A1/refunds/b1/100/c': true, 'users/b1/points': 1500, 'users/b1/pc': 'auctionBids/A1/refunds/b1/100' }));
await ok('refund claim', U('b1', { 'auctionBids/A1/refunds/b1/100/c': true, 'users/b1/points': 1000, 'users/b1/pc': 'auctionBids/A1/refunds/b1/100' }));
await no('refund claim twice', U('b1', { 'auctionBids/A1/refunds/b1/100/c': true, 'users/b1/points': 1100, 'users/b1/pc': 'auctionBids/A1/refunds/b1/100' }));
await ok('raise own bid', U('b2', { 'auctionBids/A1/top': top('b2', 200), 'users/b2/points': 800, 'users/b2/ps': 'a:A1:200' }));
await seed('auction/current/endsAt', Date.now() + 60000);
await ok('extend end', set(ref(db('b2'), 'auction/current/endsAt'), Date.now() + 120000));
await no('extend end by an hour', set(ref(db('b2'), 'auction/current/endsAt'), Date.now() + 3600000));
await no('extend end by non-top', set(ref(db('b1'), 'auction/current/endsAt'), Date.now() + 121000));
await ok('bid log', set(ref(db('b1'), 'auctionBids/A1/log/1_b1'), { uid: 'b1', amount: 1 }));

// store
await seed('users/s1', { points: 500, balance: 0 });
const order = (t) => ({ id: 7, buyerUid: 's1', items: [], totalPoints: t, status: 'placed', createdAt: now });
await no('order without paying', U('s1', { 'storeOrders/7': order(300), 'users/s1/ps': 'o:7' }));
await no('order and redeem with one payment', U('s1', { 'storeOrders/7': order(300), 'users/s1/points': 200, 'users/s1/ps': 'o:7', 'users/s1/balance': 0.02 }));
await ok('order', U('s1', { 'storeOrders/7': order(300), 'users/s1/points': 200, 'users/s1/ps': 'o:7', 'leaderboard/s1/points': 200 }));
await no('student reads orders', get(ref(db('s1'), 'storeOrders')));

// friends, chats
await ok('friend request', set(ref(db('f1'), 'friendRequests/f2/f1'), { from: 'f1' }));
await no('fake friend request', set(ref(db('f3'), 'friendRequests/f2/f1'), { from: 'f1' }));
await ok('accept: my side', set(ref(db('f2'), 'friends/f2/f1'), { uid: 'f1' }));
await ok('accept: their side', set(ref(db('f2'), 'friends/f1/f2'), { uid: 'f2' }));
await no('force a friendship', set(ref(db('f3'), 'friends/f1/f3'), { uid: 'f3' }));
await ok('chat message', U('f1', { 'privateChats/f1_f2/messages/1': { from: 'f1', text: 'hi' }, 'userChats/f1/f2/lastMessage': 'hi', 'userChats/f2/f1/lastMessage': 'hi' }));
await no('outsider reads chat', get(ref(db('f3'), 'privateChats/f1_f2')));
await ok('member reads chat', get(ref(db('f2'), 'privateChats/f1_f2/messages')));
await no('outsider reads inbox', get(ref(db('f3'), 'userChats/f1')));

// chats: clearing, purge after both cleared, replies, typing
await ok('chat message', set(ref(db('c4'), 'privateChats/c4_c5/messages/1000'), { id: 1000, from: 'c4', to: 'c5', createdAt: 1000, text: 'hi' }));
await ok('reply message', set(ref(db('c5'), 'privateChats/c4_c5/messages/2000'), { id: 2000, from: 'c5', to: 'c4', createdAt: 2000, text: 'yes', rep: { i: 1000, f: 'c4', t: 'text', x: 'hi' } }));
await no('reply without id', set(ref(db('c5'), 'privateChats/c4_c5/messages/2001'), { id: 2001, from: 'c5', to: 'c4', createdAt: 2001, text: 'x', rep: { f: 'c4' } }));
await no('reply snippet too long', set(ref(db('c5'), 'privateChats/c4_c5/messages/2002'), { id: 2002, from: 'c5', to: 'c4', createdAt: 2002, text: 'x', rep: { i: 1, f: 'c4', x: 'x'.repeat(200) } }));
await no('bad message type', set(ref(db('c5'), 'privateChats/c4_c5/messages/2003'), { id: 2003, from: 'c5', to: 'c4', createdAt: 2003, type: 'bomb' }));
await no('huge text', set(ref(db('c5'), 'privateChats/c4_c5/messages/2004'), { id: 2004, from: 'c5', to: 'c4', createdAt: 2004, text: 'x'.repeat(4001) }));
await no('remove the other\'s message before clearing', set(ref(db('c4'), 'privateChats/c4_c5/messages/2000'), null));
await ok('c1 marks cleared', set(ref(db('c4'), 'privateChats/c4_c5/cleared/c4'), 5000));
await no('c1 marks cleared for c2', set(ref(db('c4'), 'privateChats/c4_c5/cleared/c5'), 5000));
await no('outsider marks cleared', set(ref(db('c6'), 'privateChats/c4_c5/cleared/c6'), 5000));
await no('purge when only one cleared', set(ref(db('c4'), 'privateChats/c4_c5/messages/2000'), null));
await ok('c2 marks cleared', set(ref(db('c5'), 'privateChats/c4_c5/cleared/c5'), 3000));
await ok('purge the other\'s old message once both cleared', set(ref(db('c4'), 'privateChats/c4_c5/messages/2000'), null));
await ok('c1 sends a new message after clearing', set(ref(db('c4'), 'privateChats/c4_c5/messages/6000'), { id: 6000, from: 'c4', to: 'c5', createdAt: 6000, text: 'new' }));
await no('purge newer than the other\'s clear', set(ref(db('c5'), 'privateChats/c4_c5/messages/6000'), null));
await ok('typing', set(ref(db('c4'), 'chatTyping/c4_c5/c4'), { s: 't', at: 1 }));
await ok('peer reads typing', get(ref(db('c5'), 'chatTyping/c4_c5/c4')));
await no('typing as the other', set(ref(db('c4'), 'chatTyping/c4_c5/c5'), { s: 't', at: 1 }));
await no('typing bad kind', set(ref(db('c4'), 'chatTyping/c4_c5/c4'), { s: 'x', at: 1 }));
await no('outsider reads typing', get(ref(db('c6'), 'chatTyping/c4_c5/c4')));
await ok('stop typing', set(ref(db('c4'), 'chatTyping/c4_c5/c4'), null));

// live duel
const qsOk = () => Object.fromEntries(Array.from({ length: 7 }, (_, k) => [k, { q: 'سؤال؟', o: ['a', 'b', 'c', 'd'], c: k % 4 }]));
await ok('duel host creates room', set(ref(db('h1'), 'duelRooms/abc123'), { host: 'h1', hn: 'علي', subj: 'phys', n: 7, at: Date.now(), qs: qsOk() }));
await no('room for someone else', set(ref(db('h2'), 'duelRooms/abc124'), { host: 'h1', hn: 'x', subj: 'phys', n: 7, at: Date.now(), qs: qsOk() }));
await no('room with 6 questions', set(ref(db('h2'), 'duelRooms/abc125'), { host: 'h2', hn: 'x', subj: 'phys', n: 7, at: Date.now(), qs: Object.fromEntries(Array.from({ length: 6 }, (_, k) => [k, { q: 'x', o: ['a', 'b', 'c', 'd'], c: 0 }])) }));
await no('room with bad subject', set(ref(db('h2'), 'duelRooms/abc126'), { host: 'h2', hn: 'x', subj: 'PHYS!', n: 7, at: Date.now(), qs: qsOk() }));
await no('room with bad id', set(ref(db('h2'), 'duelRooms/AB'), { host: 'h2', hn: 'x', subj: 'phys', n: 7, at: Date.now(), qs: qsOk() }));
await ok('guest joins', update(ref(db('h2'), 'duelRooms/abc123'), { guest: 'h2', gn: 'زينب' }));
await no('third player joins', update(ref(db('h3'), 'duelRooms/abc123'), { guest: 'h3', gn: 'x' }));
await no('host cannot be own guest', update(ref(db('h1'), 'duelRooms/abc123'), { guest: 'h1' }));
await no('guest sets start', set(ref(db('h2'), 'duelRooms/abc123/startAt'), Date.now() + 4000));
await ok('host sets start', set(ref(db('h1'), 'duelRooms/abc123/startAt'), Date.now() + 4000));
await no('start twice', set(ref(db('h1'), 'duelRooms/abc123/startAt'), Date.now() + 5000));
await ok('my answer', set(ref(db('h2'), 'duelRooms/abc123/p/h2/ans/0'), { i: 2, t: 3400 }));
await no('answer again', set(ref(db('h2'), 'duelRooms/abc123/p/h2/ans/0'), { i: 1, t: 100 }));
await no('answer for the other', set(ref(db('h2'), 'duelRooms/abc123/p/h1/ans/0'), { i: 1, t: 100 }));
await no('answer out of range', set(ref(db('h1'), 'duelRooms/abc123/p/h1/ans/1'), { i: 7, t: 100 }));
await no('answer too slow', set(ref(db('h1'), 'duelRooms/abc123/p/h1/ans/2'), { i: 1, t: 99999 }));
await no('answer to question 9', set(ref(db('h1'), 'duelRooms/abc123/p/h1/ans/9'), { i: 1, t: 100 }));
await no('outsider answers', set(ref(db('h3'), 'duelRooms/abc123/p/h3/ans/0'), { i: 1, t: 100 }));
await ok('opponent reads room', get(ref(db('h2'), 'duelRooms/abc123')));
await no('guest reads room', get(ref(db(null), 'duelRooms/abc123')));
await no('guest deletes room', set(ref(db('h2'), 'duelRooms/abc123'), null));
await ok('host deletes room', set(ref(db('h1'), 'duelRooms/abc123'), null));
await ok('join queue', set(ref(db('h1'), 'duelQueue/phys/h1'), { n: 'علي', at: Date.now() }));
await no('queue as someone else', set(ref(db('h2'), 'duelQueue/phys/h3'), { n: 'x', at: Date.now() }));
await ok('claim removes the other from queue', set(ref(db('h2'), 'duelQueue/phys/h1'), null));
await no('queue bad subject', set(ref(db('h1'), 'duelQueue/PHYS!/h1'), { n: 'x', at: Date.now() }));
await ok('match notice', set(ref(db('h2'), 'duelMatch/h1'), 'abc123'));
await no('match notice junk', set(ref(db('h2'), 'duelMatch/h1'), 'hello world'));
await ok('owner reads match', get(ref(db('h1'), 'duelMatch/h1')));
await no('other reads match', get(ref(db('h2'), 'duelMatch/h1')));
await ok('host creates room 2', set(ref(db('h1'), 'duelRooms/xyz789'), { host: 'h1', hn: 'علي', subj: 'mix', n: 7, at: Date.now(), qs: qsOk() }));
await ok('invite friend', set(ref(db('h1'), 'duelInv/h2/xyz789'), { from: 'h1', fn: 'علي', subj: 'mix', at: Date.now() }));
await no('invite without room', set(ref(db('h3'), 'duelInv/h2/nope11'), { from: 'h3', fn: 'x', subj: 'mix', at: Date.now() }));
await no('invite as someone else', set(ref(db('h3'), 'duelInv/h2/xyz789'), { from: 'h1', fn: 'x', subj: 'mix', at: Date.now() }));
await ok('friend reads invites', get(ref(db('h2'), 'duelInv/h2')));
await no('other reads invites', get(ref(db('h3'), 'duelInv/h2')));
await ok('friend declines', set(ref(db('h2'), 'duelInv/h2/xyz789'), null));

// twins
await ok('queue', set(ref(db('t1'), 'twinQueue/s/t1'), { alias: 'a', at: now }));
await ok('claim', runTransaction(ref(db('t2'), 'twinQueue/s/t1/claimedBy'), (c) => (c ? undefined : 't2')));
await ok('pair', U('t2', { 'twins/p1': { stage: 's', members: { t1: { alias: 'a' }, t2: { alias: 'b' } } }, 'twinOf/t1': 'p1', 'twinOf/t2': 'p1', 'twinQueue/s/t1': null, 'twinQueue/s/t2': null }));
await no('bogus twinOf', set(ref(db('t3'), 'twinOf/t1'), 'p9'));
await ok('end twin', U('t1', { 'twins/p1/ended': now, 'twinOf/t1': null, 'twinOf/t2': null }));

// public counters and guest writes
await ok('error report', runTransaction(ref(db(null), 'errors/2026-01-01_x'), (c) => ({ msg: 'e', n: (c && c.n || 0) + 1 })));
await ok('device ping', update(ref(db(null), 'devices/abc'), { last: now, gov: '1' }));
await ok('opens +1', runTransaction(ref(db(null), 'stats/daily/d/opens'), (c) => (c || 0) + 1));
await no('opens +5', set(ref(db(null), 'stats/daily/d/opens'), 10));
await ok('a section opened +1', update(ref(db('u1'), 'stats/sec/2026-12-30'), { 'مطر بغداد': increment(1), 'المؤقت': increment(1) }));
await ok('and again', update(ref(db('u2'), 'stats/sec/2026-12-30'), { 'المؤقت': increment(1) }));
await no('a section +50', update(ref(db('u1'), 'stats/sec/2026-12-30'), { 'المؤقت': increment(50) }));
await no('a section back to 0', set(ref(db('u1'), 'stats/sec/2026-12-30/المؤقت'), 0));
await no('a section removed', set(ref(db('u1'), 'stats/sec/2026-12-30/المؤقت'), null));
await no('a section by a guest', update(ref(db(null), 'stats/sec/2026-12-30'), { 'المؤقت': increment(1) }));
await no('a day that is not a day', update(ref(db('u1'), 'stats/sec/x'), { 'المؤقت': increment(1) }));
await no('a name too long', update(ref(db('u1'), 'stats/sec/2026-12-30'), { ['ا'.repeat(41)]: increment(1) }));
await no('a student reads the sections', get(ref(db('u1'), 'stats/sec')));
await ok('the panel reads them', get(ref(db('adm'), 'stats/sec')));

// بنك الأسئلة
const Q = { q: 'ما وحدة قياس القدرة؟', o: ['الواط', 'الجول', 'النيوتن', 'الأوم'], at: now };
await ok('the panel adds a question', set(ref(db('adm'), 'qbank/phys/q1'), Q));
await ok('hides a built-in one', set(ref(db('adm'), 'qbank/phys/b1x'), { off: true, at: now }));
await ok('takes a waiting one', update(ref(db('adm')), { 'qbankNew/n1': { ...Q, s: 'phys', f: 'x' } }));
await ok('approves it', update(ref(db('adm')), { 'qbankNew/n1': null, 'qbank/chem/q2': Q }));
await ok('removes one', set(ref(db('adm'), 'qbank/chem/q2'), null));
await no('three answers', set(ref(db('adm'), 'qbank/phys/q3'), { ...Q, o: ['1', '2', '3'] }));
await no('five answers', set(ref(db('adm'), 'qbank/phys/q3'), { ...Q, o: ['1', '2', '3', '4', '5'] }));
await no('an unknown subject', set(ref(db('adm'), 'qbank/zzz/q3'), Q));
await ok('a student reads the bank', get(ref(db('u1'), 'qbank')));
await no('a guest reads the bank', get(ref(db(null), 'qbank')));
await no('a student writes a question', set(ref(db('u1'), 'qbank/phys/q9'), Q));
await no('a student hides a question', set(ref(db('u1'), 'qbank/phys/q1/off'), true));
await no('a student reads what waits', get(ref(db('u1'), 'qbankNew')));
await no('a student reads the push log', get(ref(db('u1'), 'pushLog')));
await no('a student reads the panel settings', get(ref(db('u1'), 'panelCfg')));
await ok('forest +1', runTransaction(ref(db('u1'), 'forest/govs/g1'), (c) => ({ t: ((c && c.t) || 0) + 1, m: ((c && c.m) || 0) + 45 })));
await no('forest +100 trees', set(ref(db('u1'), 'forest/govs/g1'), { t: 100, m: 45 }));
await no('forest guest', runTransaction(ref(db(null), 'forest/govs/g1'), (c) => ({ t: ((c && c.t) || 0) + 1, m: ((c && c.m) || 0) + 45 })));
await ok('gov war', runTransaction(ref(db('u1'), 'govWar/w1/g1'), (c) => ({ minutes: ((c && c.minutes) || 0) + 60, sessions: ((c && c.sessions) || 0) + 1 })));
await ok('golden +1', runTransaction(ref(db('u1'), 'golden/d/n'), (c) => (c || 0) + 1));

// dreams and polls
await no('guest dream', set(ref(db(null), 'dreams/1'), { t: 'x', o: 'd_1', amen: 0 }));
await ok('dream', set(ref(db('u1'), 'dreams/2'), { id: 2, t: 'x', o: 'u1', amen: 0 }));
await ok('amen by guest', runTransaction(ref(db(null), 'dreams/2/amen'), (c) => (c || 0) + 1));
await no('amen +10', set(ref(db('u2'), 'dreams/2/amen'), 50));
await no('delete other dream', set(ref(db('u2'), 'dreams/2'), null));
await ok('delete my dream', set(ref(db('u1'), 'dreams/2'), null));
await ok('vote guest', runTransaction(ref(db(null), 'pollVotes/p/d_x'), (c) => (c === null ? 1 : undefined)));
await no('vote as someone else', set(ref(db('u1'), 'pollVotes/p/u2'), 1));
await ok('count +1', runTransaction(ref(db(null), 'polls/p/counts/1'), (c) => (c || 0) + 1));
await no('edit poll', set(ref(db('u1'), 'polls/p/q'), 'x'));
// reports
await ok('student reports', set(ref(db('u1'), 'reports/1'), { id: 1, reporterUid: 'u1', reporterName: 'x', type: 'thread', targetUid: 'u2', ref: 'forumThreads/5', snippet: 'abc', reason: 'شتائم', note: 'n', createdAt: now, status: 'open' }));
await ok('old style report', set(ref(db('u1'), 'reports/2'), { id: 2, reporterUid: 'u1', targetUid: 'u2', messageId: 9, reason: 'x', createdAt: now, status: 'open' }));
await no('report as someone else', set(ref(db('u1'), 'reports/3'), { id: 3, reporterUid: 'u2', reason: 'x', createdAt: now }));
await no('overwrite report', set(ref(db('u1'), 'reports/1'), { id: 1, reporterUid: 'u1', reason: 'y', createdAt: now }));
await no('report huge reason', set(ref(db('u1'), 'reports/4'), { id: 4, reporterUid: 'u1', reason: 'x'.repeat(401), createdAt: now }));
await no('report bad type', set(ref(db('u1'), 'reports/5'), { id: 5, reporterUid: 'u1', reason: 'x', type: 'bomb', createdAt: now }));
await no('report bad ref', set(ref(db('u1'), 'reports/6'), { id: 6, reporterUid: 'u1', reason: 'x', ref: '../users/u2', createdAt: now }));
await no('guest report', set(ref(db(null), 'reports/7'), { id: 7, reporterUid: 'x', reason: 'x', createdAt: now }));
await no('student reads reports', get(ref(db('u1'), 'reports')));
await ok('admin reads reports', get(ref(db('adm'), 'reports')));
await ok('admin closes report', update(ref(db('adm'), 'reports/1'), { status: 'done' }));
await ok('join through u1 link', set(ref(db('u2'), 'refJoin/u1/u2'), 1700000000000));
await no('join twice', set(ref(db('u2'), 'refJoin/u1/u2'), 1700000000001));
await no('join as someone else', set(ref(db('u1'), 'refJoin/u3/u2'), 1));
await no('join own link', set(ref(db('u1'), 'refJoin/u1/u1'), 1));
await no('guest join', set(ref(db(null), 'refJoin/u1/d_x'), 1));
await ok('inviter reads list', get(ref(db('u1'), 'refJoin/u1')));
await no('other reads list', get(ref(db('u2'), 'refJoin/u1')));

// big handouts in pieces (resourceFiles/{id}/{i}) next to the old single string
await ok('admin saves a handout as one string', set(ref(db('adm'), 'resourceFiles/h1'), 'data:application/pdf;base64,AAAA'));
await ok('admin saves a handout piece (1 MiB of Base64)', set(ref(db('adm'), 'resourceFiles/h2/0'), 'A'.repeat(1048576)));
await ok('and more pieces', set(ref(db('adm'), 'resourceFiles/h2/1'), 'B'.repeat(1048576)));
await no('a piece over 1.5 million characters is refused', set(ref(db('adm'), 'resourceFiles/h2/2'), 'C'.repeat(1500001)));
await no('a piece must be text', set(ref(db('adm'), 'resourceFiles/h2/3'), 12345));
await no('a single string over 10 million characters is still refused', set(ref(db('adm'), 'resourceFiles/h3'), 'D'.repeat(10000001)));
await no('a student cannot save handout pieces', set(ref(db('u1'), 'resourceFiles/h4/0'), 'A'));
await ok('anyone reads a piece', get(ref(db(null), 'resourceFiles/h2/0')));
await ok('the admin deletes a whole handout at once', set(ref(db('adm'), 'resourceFiles/h2'), null));

// phone index
await ok('phone claim', set(ref(db('u1'), 'phoneIndex/0770'), { e: 'a@b.c', u: 'u1' }));
await no('phone steal', set(ref(db('u2'), 'phoneIndex/0770'), { e: 'x@b.c', u: 'u2' }));
await no('guest cannot read a phone record (the email is not public)', get(ref(db(null), 'phoneIndex/0770')));
await no('another student cannot read it', get(ref(db('u2'), 'phoneIndex/0770')));
await ok('the owner reads their own', get(ref(db('u1'), 'phoneIndex/0770')));
await ok('the admin reads it', get(ref(db('adm'), 'phoneIndex/0770')));
await no('guest lists phones', get(ref(db(null), 'phoneIndex')));

// review cards
await ok('own cards', update(ref(db('u1'), 'userCards/u1'), { 'cards/c1': { f: 'q', b: 'a', u: 1 }, 'days/2026-01-01': 3 }));
await ok('read own cards', get(ref(db('u1'), 'userCards/u1')));
await no('read other cards', get(ref(db('u2'), 'userCards/u1')));
await no('write other cards', set(ref(db('u2'), 'userCards/u1/cards/c2'), { f: 'x' }));

// voice note
await ok('admin posts voice note', set(ref(db('adm'), 'voiceNote'), { id: 'v1', dur: 10, at: now }));
await no('student posts voice note', set(ref(db('u1'), 'voiceNote'), { id: 'v2', dur: 10, at: now }));
await ok('guest reads voice audio', get(ref(db(null), 'voiceNoteAudio')));
await ok('guest counts a play', set(ref(db(null), 'voiceNoteStats/v1/plays'), 1));
await no('play count jumps', set(ref(db(null), 'voiceNoteStats/v1/plays'), 50));
await ok('student marks listened', set(ref(db('u1'), 'voiceListeners/v1/u1'), { n: 'U', at: now, done: true }));
await no('student marks someone else', set(ref(db('u1'), 'voiceListeners/v1/u2'), { n: 'U', at: now }));
await no('student reads listeners', get(ref(db('u1'), 'voiceListeners/v1')));
await ok('admin reads listeners', get(ref(db('adm'), 'voiceListeners/v1')));

// YouTube rooms
const room = { meta: { host: 'h1', title: 'فيزياء', at: now }, members: { h1: { n: 'H', j: now } } };
await no('create room for someone else', set(ref(db('x1'), 'ytRooms/r1'), room));
await ok('host creates room', set(ref(db('h1'), 'ytRooms/r1'), room));
await ok('host adds video', set(ref(db('h1'), 'ytRooms/r1/queue/q1'), { v: 'dQw4w9WgXcQ', t: '', by: 'h1', at: now }));
await no('bad video id', set(ref(db('h1'), 'ytRooms/r1/queue/q2'), { v: 'bad', by: 'h1', at: now }));
await ok('host plays for all', set(ref(db('h1'), 'ytRooms/r1/meta/cur'), 'q1'));
await no('member plays for all', set(ref(db('m1'), 'ytRooms/r1/meta/cur'), 'q1'));
await no('stranger writes progress before joining', set(ref(db('m1'), 'ytRooms/r1/prog/m1'), { k: 'q1', t: 1, d: 100, p: 1, at: now }));
await ok('student joins', set(ref(db('m1'), 'ytRooms/r1/members/m1'), { n: 'M', j: now }));
await no('student adds another member', set(ref(db('m1'), 'ytRooms/r1/members/m9'), { n: 'Z', j: now }));
await ok('member progress', set(ref(db('m1'), 'ytRooms/r1/prog/m1'), { k: 'q1', t: 10, d: 100, p: 1, at: now }));
await no('member writes someone else progress', set(ref(db('m1'), 'ytRooms/r1/prog/h1'), { k: 'q1', t: 10, d: 100, p: 1, at: now }));
await ok('member done', set(ref(db('m1'), 'ytRooms/r1/done/m1/q1'), true));
// saved marks and notes of the room
const nt = { u: 'm1', n: 'M', k: 'q1', v: 'dQw4w9WgXcQ', s: 754, c: 'hard', at: now };
await ok('member saves a mark at a moment', set(ref(db('m1'), 'ytRooms/r1/notes/n1'), nt));
await ok('member saves a note with text', set(ref(db('m1'), 'ytRooms/r1/notes/n2'), { ...nt, c: 'note', x: 'ارجع لهذي الدقيقة قبل الامتحان' }));
await ok('host saves one too', set(ref(db('h1'), 'ytRooms/r1/notes/n3'), { ...nt, u: 'h1', n: 'H', c: 'imp' }));
await no('a note in someone else name', set(ref(db('m1'), 'ytRooms/r1/notes/n4'), { ...nt, u: 'h1' }));
await no('an outsider saves a note', set(ref(db('o1'), 'ytRooms/r1/notes/n5'), { ...nt, u: 'o1' }));
await no('an unknown kind', set(ref(db('m1'), 'ytRooms/r1/notes/n6'), { ...nt, c: 'zzz' }));
await no('a negative second', set(ref(db('m1'), 'ytRooms/r1/notes/n7'), { ...nt, s: -1 }));
await no('a note over 300 characters', set(ref(db('m1'), 'ytRooms/r1/notes/n8'), { ...nt, c: 'note', x: 'ا'.repeat(301) }));
await no('a bad video id', set(ref(db('m1'), 'ytRooms/r1/notes/n9'), { ...nt, v: 'bad' }));
await no('a stray field', set(ref(db('m1'), 'ytRooms/r1/notes/n10'), { ...nt, junk: 1 }));
await no('missing second', set(ref(db('m1'), 'ytRooms/r1/notes/n11'), { u: 'm1', n: 'M', k: 'q1', c: 'ok', at: now }));
await no('a member deletes the host note', set(ref(db('m1'), 'ytRooms/r1/notes/n3'), null));
await ok('a member deletes his own note', set(ref(db('m1'), 'ytRooms/r1/notes/n1'), null));
await ok('the host deletes a member note', set(ref(db('h1'), 'ytRooms/r1/notes/n2'), null));
await ok('a signed-in student reads the room notes', get(ref(db('m1'), 'ytRooms/r1/notes')));
await no('a guest reads the room notes', get(ref(db(null), 'ytRooms/r1/notes')));
// questions and answers on a moment (kinds ask / ans, ans points at its question)
await ok('member asks a question', set(ref(db('m1'), 'ytRooms/r1/notes/a1'), { ...nt, c: 'ask', x: 'ليش طلع هذا الناتج؟' }));
await ok('host answers it', set(ref(db('h1'), 'ytRooms/r1/notes/a2'), { ...nt, u: 'h1', n: 'H', c: 'ans', x: 'لأن...', p: 'a1' }));
await no('a parent id over 20 characters', set(ref(db('m1'), 'ytRooms/r1/notes/a3'), { ...nt, c: 'ans', p: 'x'.repeat(21) }));
// shared checklist
const td = { x: 'احفظ القانون الثاني', u: 'm1', n: 'M', at: now };
await ok('member adds a checklist item', set(ref(db('m1'), 'ytRooms/r1/todo/t1'), td));
await no('item in someone else name', set(ref(db('m1'), 'ytRooms/r1/todo/t2'), { ...td, u: 'h1' }));
await no('outsider adds an item', set(ref(db('o1'), 'ytRooms/r1/todo/t3'), { ...td, u: 'o1' }));
await no('empty item', set(ref(db('m1'), 'ytRooms/r1/todo/t4'), { ...td, x: '' }));
await no('item over 100 characters', set(ref(db('m1'), 'ytRooms/r1/todo/t5'), { ...td, x: 'ا'.repeat(101) }));
await ok('the host ticks a member item', update(ref(db('h1'), 'ytRooms/r1/todo/t1'), { d: true, dn: 'H' }));
await no('the host rewrites a member item text', update(ref(db('h1'), 'ytRooms/r1/todo/t1'), { x: 'شي ثاني' }));
await no('an outsider ticks', update(ref(db('o1'), 'ytRooms/r1/todo/t1'), { d: false }));
await ok('the member unticks', update(ref(db('m1'), 'ytRooms/r1/todo/t1'), { d: false, dn: null }));
await ok('the host deletes a member item', set(ref(db('h1'), 'ytRooms/r1/todo/t1'), null));
// voice line presence and its connection messages
await ok('member joins the voice line', set(ref(db('m1'), 'ytRooms/r1/voice/m1'), { n: 'M', s: 'abc', m: false, at: now }));
await no('presence for someone else', set(ref(db('m1'), 'ytRooms/r1/voice/h1'), { n: 'H', at: now }));
await no('outsider joins the voice line', set(ref(db('o1'), 'ytRooms/r1/voice/o1'), { n: 'O', at: now }));
await ok('member leaves the voice line', set(ref(db('m1'), 'ytRooms/r1/voice/m1'), null));
await ok('member signals another member', set(ref(db('m1'), 'ytSig/r1/h1/m1/k1'), { t: 'offer', d: 'sdp', at: now, s: 'abc' }));
await no('signal in someone else name', set(ref(db('m1'), 'ytSig/r1/h1/x9/k2'), { t: 'offer', d: 'sdp', at: now }));
await no('outsider signals a member', set(ref(db('o1'), 'ytSig/r1/h1/o1/k3'), { t: 'offer', d: 'sdp', at: now }));
await no('bad signal type', set(ref(db('m1'), 'ytSig/r1/h1/m1/k4'), { t: 'zzz', d: 'x', at: now }));
await no('the sender reads the receiver box', get(ref(db('m1'), 'ytSig/r1/h1')));
await ok('the receiver reads its box', get(ref(db('h1'), 'ytSig/r1/h1')));
await ok('the receiver clears a message', set(ref(db('h1'), 'ytSig/r1/h1/m1/k1'), null));
// any member adds videos to the room list; only the adder or the host removes them
await ok('member adds a video to the list', set(ref(db('m1'), 'ytRooms/r1/queue/qm1'), { v: 'aqz-KE-bpKQ', t: 'x', by: 'm1', at: now }));
await no('member adds a video in someone else name', set(ref(db('m1'), 'ytRooms/r1/queue/qm2'), { v: 'aqz-KE-bpKQ', t: 'x', by: 'h1', at: now }));
await no('outsider adds a video', set(ref(db('o1'), 'ytRooms/r1/queue/qm3'), { v: 'aqz-KE-bpKQ', t: 'x', by: 'o1', at: now }));
await no('member replaces the host video', set(ref(db('m1'), 'ytRooms/r1/queue/q1'), { v: 'aqz-KE-bpKQ', t: 'x', by: 'm1', at: now }));
await no('member deletes the host video', set(ref(db('m1'), 'ytRooms/r1/queue/q1'), null));
await no('member edits his own video after adding', set(ref(db('m1'), 'ytRooms/r1/queue/qm1'), { v: 'dQw4w9WgXcQ', t: 'x', by: 'm1', at: now }));
await ok('member removes the video he added', set(ref(db('m1'), 'ytRooms/r1/queue/qm1'), null));
await ok('member adds another', set(ref(db('m1'), 'ytRooms/r1/queue/qm4'), { v: 'aqz-KE-bpKQ', t: 'x', by: 'm1', at: now }));
await ok('host removes a member video', set(ref(db('h1'), 'ytRooms/r1/queue/qm4'), null));
await ok('member chats', set(ref(db('m1'), 'ytRooms/r1/chat/c1'), { u: 'm1', n: 'M', m: 'ما فهمت هنا', at: now, k: 'q1', s: 30 }));
await ok('member reacts', set(ref(db('m1'), 'ytRooms/r1/react/m1'), { r: 'ok', at: now }));
await no('outsider reacts', set(ref(db('o1'), 'ytRooms/r1/react/o1'), { r: 'ok', at: now }));
await no('outsider chats', set(ref(db('o1'), 'ytRooms/r1/chat/c2'), { u: 'o1', n: 'O', m: 'x', at: now }));
await no('member deletes host message', (async () => { await seed('ytRooms/r1/chat/c3', { u: 'h1', n: 'H', m: 'y', at: now }); return set(ref(db('m1'), 'ytRooms/r1/chat/c3'), null); })());
await ok('member invites a friend', set(ref(db('m1'), 'ytInvites/f1/r1'), { from: 'm1', fn: 'M', t: 'فيزياء', at: now }));
await no('outsider invites', set(ref(db('o1'), 'ytInvites/f1/r1'), { from: 'o1', fn: 'O', t: 'x', at: now }));
await ok('friend reads invites', get(ref(db('f1'), 'ytInvites/f1')));
await no('others read invites', get(ref(db('m1'), 'ytInvites/f1')));
await ok('friend declines', set(ref(db('f1'), 'ytInvites/f1/r1'), null));
await ok('host kicks', U('h1', { 'ytRooms/r1/kicked/m1': true, 'ytRooms/r1/members/m1': null, 'ytRooms/r1/prog/m1': null }));
await no('kicked student rejoins', set(ref(db('m1'), 'ytRooms/r1/members/m1'), { n: 'M', j: now }));
await no('member closes room', set(ref(db('m2'), 'ytRooms/r1'), null));
await ok('host closes room', set(ref(db('h1'), 'ytRooms/r1'), null));

// students' map
const TS = { '.sv': 'timestamp' };
await ok('student joins the map', update(ref(db('s1'), 'studentMap/s1'), { g: 'بغداد', t: TS, m: 'happy', d: '2026-09-29' }));
await no('unknown governorate', update(ref(db('s2'), 'studentMap/s2'), { g: 'لندن', t: TS }));
await no('unknown mood', update(ref(db('s1'), 'studentMap/s1'), { m: 'x' }));
await no('extra field', update(ref(db('s1'), 'studentMap/s1'), { name: 'Ali' }));
await no('writes another student', update(ref(db('s1'), 'studentMap/s9'), { g: 'بغداد', t: TS }));
await ok('student reads the map', get(ref(db('s2'), 'studentMap')));
await no('guest reads the map', get(ref(db(null), 'studentMap')));
await ok('reaction from my governorate', U('s1', { 'mapReacts/a1': { u: 's1', g: 'بغداد', e: 'heart', t: TS }, 'studentMap/s1/r': TS }));
await no('reaction again at once', U('s1', { 'mapReacts/a2': { u: 's1', g: 'بغداد', e: 'fire', t: TS }, 'studentMap/s1/r': TS }));
await no('reaction without moving r', set(ref(db('s1'), 'mapReacts/a3'), { u: 's1', g: 'بغداد', e: 'heart', t: TS }));
await ok('student 3 joins', update(ref(db('s3'), 'studentMap/s3'), { g: 'البصرة', t: TS }));
await no('reaction from another governorate', U('s3', { 'mapReacts/a4': { u: 's3', g: 'بغداد', e: 'heart', t: TS }, 'studentMap/s3/r': TS }));
await no('reaction as someone else', U('s3', { 'mapReacts/a5': { u: 's1', g: 'البصرة', e: 'heart', t: TS }, 'studentMap/s3/r': TS }));
await no('unknown reaction', U('s3', { 'mapReacts/a6': { u: 's3', g: 'البصرة', e: 'bomb', t: TS }, 'studentMap/s3/r': TS }));
await no('reaction with a message', U('s3', { 'mapReacts/a7': { u: 's3', g: 'البصرة', e: 'heart', t: TS, x: 'hi' }, 'studentMap/s3/r': TS }));
await ok('reaction from Basra', U('s3', { 'mapReacts/a8': { u: 's3', g: 'البصرة', e: 'laugh', t: TS }, 'studentMap/s3/r': TS }));
await no('clears a fresh reaction', set(ref(db('s1'), 'mapReacts/a8'), null));
await seed('mapReacts/old', { u: 's3', g: 'البصرة', e: 'laugh', t: now - 120000 });
await ok('clears an old reaction', set(ref(db('s1'), 'mapReacts/old'), null));
await ok('student reads reactions', get(ref(db('s2'), 'mapReacts')));

// store
await ok('admin adds a category', set(ref(db('adm'), 'shop/cats/c1'), { n: 'قرطاسية', o: 1 }));
await no('student adds a category', set(ref(db('u1'), 'shop/cats/c2'), { n: 'x', o: 2 }));
await no('category without a name', set(ref(db('adm'), 'shop/cats/c3'), { n: '', o: 3 }));
await ok('admin publishes a product', update(ref(db('adm')), { 'shop/items/p1': { n: 'دفتر', d: 'دفتر 100 ورقة', cat: 'c1', img: 'data:image/jpeg;base64,AAAA', price: '2,000 دينار', tt: 'https://www.tiktok.com/@shop/video/123', buy: 'https://wa.me/964000', at: now }, 'shop/imgs/p1': 'data:image/jpeg;base64,BBBB' }));
await ok('short TikTok link', set(ref(db('adm'), 'shop/items/p2'), { n: 'قلم', cat: 'c1', img: 'https://example.com/a.jpg', tt: 'https://vm.tiktok.com/ZMabc/' }));
await no('video link from another site', set(ref(db('adm'), 'shop/items/p3'), { n: 'قلم', cat: 'c1', img: 'x', tt: 'https://evil.com/tiktok.com/' }));
await no('buy link not https', set(ref(db('adm'), 'shop/items/p4'), { n: 'قلم', cat: 'c1', img: 'x', buy: 'javascript:alert(1)' }));
await no('product without a picture', set(ref(db('adm'), 'shop/items/p5'), { n: 'قلم', cat: 'c1' }));
await no('student publishes a product', set(ref(db('u1'), 'shop/items/p6'), { n: 'قلم', cat: 'c1', img: 'x' }));
await no('student edits a product', set(ref(db('u1'), 'shop/items/p1/price'), '1 دينار'));
await ok('guest reads the store', get(ref(db(null), 'shop')));

// store orders
await ok('admin sets the points rate', set(ref(db('adm'), 'shop/rate'), 10));
await ok('price in dinar', set(ref(db('adm'), 'shop/items/p1/pd'), 10000));
await seed('users/b1', { points: 150000, balance: 0, pAt: 0 });
const ord = (u, pay, extra) => Object.assign({ u, name: 'علي', phone: '07701234567', gov: 'بغداد', addr: 'الكرادة، قرب ساحة كهرمانة', items: { p1: { n: 'دفتر', q: 2, pd: 10000, pp: 100000 } }, totalD: 20000, totalP: 100000, pay, st: 'new', at: TS }, extra || {});
await ok('cash order', U('b1', { 'shopOrders/o1': ord('b1', 'cash'), 'shopMine/b1/o1': true }));
await no('points order without paying', set(ref(db('b1'), 'shopOrders/o2'), ord('b1', 'points')));
await ok('points order paid', U('b1', { 'shopOrders/o3': ord('b1', 'points'), 'shopMine/b1/o3': true, 'users/b1/points': 50000, 'users/b1/ps': 's:o3' }));
await no('same payment for a second order', U('b1', { 'shopOrders/o4': ord('b1', 'points'), 'users/b1/points': 0, 'users/b1/ps': 's:o3' }));
await no('order for someone else', set(ref(db('b1'), 'shopOrders/o5'), ord('b2', 'cash')));
await no('bad phone', set(ref(db('b1'), 'shopOrders/o6'), ord('b1', 'cash', { phone: 'call me' })));
await no('unknown governorate in order', set(ref(db('b1'), 'shopOrders/o7'), ord('b1', 'cash', { gov: 'دبي' })));
await no('order marked done by the student', set(ref(db('b1'), 'shopOrders/o8'), ord('b1', 'cash', { st: 'done' })));
await no('student changes the status', set(ref(db('b1'), 'shopOrders/o1/st'), 'done'));
await ok('student reads own order', get(ref(db('b1'), 'shopOrders/o1')));
await no('another student reads it', get(ref(db('u1'), 'shopOrders/o1')));
await no('student lists all orders', get(ref(db('b1'), 'shopOrders')));
await ok('student reads own list', get(ref(db('b1'), 'shopMine/b1')));
await ok('admin lists orders', get(ref(db('adm'), 'shopOrders')));
await ok('admin moves the order on', set(ref(db('adm'), 'shopOrders/o3/st'), 'sent'));
await no('unknown status', set(ref(db('adm'), 'shopOrders/o3/st'), 'lost'));
// initiatives (مبادرات)
await ok('admin posts an initiative', set(ref(db('adm'), 'shop/inits/i1'), { t: 'حملة تنظيف المدرسة', d: 'نجتمع يوم الجمعة', place: 'بغداد', goal: 50, end: now + 86400000, link: 'https://wa.me/964000', at: now }));
await no('student posts an initiative', set(ref(db('u1'), 'shop/inits/i9'), { t: 'x', at: now }));
await no('initiative without a title', set(ref(db('adm'), 'shop/inits/i8'), { d: 'x', at: now }));
await no('initiative link not https', set(ref(db('adm'), 'shop/inits/i1/link'), 'javascript:alert(1)'));
await no('initiative goal zero', set(ref(db('adm'), 'shop/inits/i1/goal'), 0));
const rq = (u, x = {}) => Object.assign({ at: TS, n: 'علي', phone: '07701234567', gov: 'بغداد', dist: 'الكرخ', near: 'قرب جامع الرحمن', st: 'new' }, x);
const ask = (u, id, x, j = true) => update(ref(db(u)), Object.assign({ ['shopInitReq/' + id + '/' + u]: rq(u, x) }, j ? { ['shopInitJoin/' + id + '/' + u]: { at: TS } } : {}));
await ok('student asks for the free item', ask('j1', 'i1'));
await ok('count mark with the governorate', update(ref(db('g1')), { 'shopInitReq/i1/g1': rq('g1'), 'shopInitJoin/i1/g1': { at: TS, g: 'البصرة' } }));
await no('count mark with a made-up governorate', update(ref(db('g2')), { 'shopInitReq/i1/g2': rq('g2'), 'shopInitJoin/i1/g2': { at: TS, g: 'دبي' } }));
await ok('student reads own request', get(ref(db('j1'), 'shopInitReq/i1/j1')));
await ok('panel marks a request out of the queue', set(ref(db('adm'), 'shopInitJoin/i1/j1/s'), true));
await no('student marks own request out of the queue', set(ref(db('j1'), 'shopInitJoin/i1/j1/s'), true));
await no('queue mark must be true', set(ref(db('adm'), 'shopInitJoin/i1/j1/s'), 'x'));
await ok('panel puts it back in the queue', set(ref(db('adm'), 'shopInitJoin/i1/j1/s'), null));
await no('another student reads the request', get(ref(db('j2'), 'shopInitReq/i1/j1')));
await no('student lists all requests', get(ref(db('j2'), 'shopInitReq/i1')));
await ok('signed student reads the count', get(ref(db('j2'), 'shopInitJoin/i1')));
await no('guest reads the count', get(ref(db(null), 'shopInitJoin')));
await no('ask twice', ask('j1', 'i1'));
await no('request without the count mark', ask('j2', 'i1', {}, false));
await no('count mark without a request', set(ref(db('j2'), 'shopInitJoin/i1/j2'), { at: TS }));
await no('request for someone else', update(ref(db('j2')), { 'shopInitReq/i1/j3': rq('j3'), 'shopInitJoin/i1/j3': { at: TS } }));
await no('bad phone', ask('j2', 'i1', { phone: '12345' }));
await no('unknown governorate', ask('j2', 'i1', { gov: 'دبي' }));
await no('no district', ask('j2', 'i1', { dist: '' }));
await no('no landmark', ask('j2', 'i1', { near: 'x' }));
await no('request already sent', ask('j2', 'i1', { st: 'done' }));
await no('request with extra field', ask('j2', 'i1', { pts: 5 }));
await no('student changes the status', set(ref(db('j1'), 'shopInitReq/i1/j1/st'), 'done'));
await no('ask for one that does not exist', ask('j2', 'nope'));
await ok('student takes it back', update(ref(db('j1')), { 'shopInitReq/i1/j1': null, 'shopInitJoin/i1/j1': null }));
await no('remove the count mark but keep the request', (async () => { await ask('j1', 'i1'); await set(ref(db('j1'), 'shopInitJoin/i1/j1'), null); })());
await ok('admin reads all requests', get(ref(db('adm'), 'shopInitReq')));
await ok('admin marks it sent', set(ref(db('adm'), 'shopInitReq/i1/j1/st'), 'sent'));
await no('unknown status', set(ref(db('adm'), 'shopInitReq/i1/j1/st'), 'lost'));
await ok('admin: processing / approved / rejected', update(ref(db('adm'), 'shopInitReq/i1/j1'), { st: 'processing' }).then(() => update(ref(db('adm'), 'shopInitReq/i1/j1'), { st: 'approved' })).then(() => update(ref(db('adm'), 'shopInitReq/i1/j1'), { st: 'rejected', msg: 'خلصت الكمية' })));
await no('admin note too long', set(ref(db('adm'), 'shopInitReq/i1/j1/msg'), 'x'.repeat(201)));
await no('student writes a note', set(ref(db('j1'), 'shopInitReq/i1/j1/msg'), 'x'));
await ok('admin adds numbers from outside the app', set(ref(db('adm'), 'shop/initExtra/i1'), { n: 120, done: 95, prog: 10 }));
await no('student adds numbers', set(ref(db('j1'), 'shop/initExtra/i1/n'), 5));
await no('negative numbers', set(ref(db('adm'), 'shop/initExtra/i1/done'), -1));
await ok('admin keeps the public numbers', set(ref(db('adm'), 'shop/initStats/i1'), { n: 10, done: 4, prog: 3, at: now }));
await no('student writes the numbers', set(ref(db('j1'), 'shop/initStats/i1'), { n: 999, done: 999, prog: 0 }));
await no('numbers missing a field', set(ref(db('adm'), 'shop/initStats/i2'), { n: 1 }));
await ok('guest reads the numbers', get(ref(db(null), 'shop/initStats')));
await ok('admin adds a delivery photo', set(ref(db('adm'), 'shop/inits/i1/proof/p1'), 'data:image/jpeg;base64,AAAA'));
await no('a photo that is not a picture', set(ref(db('adm'), 'shop/inits/i1/proof/p2'), 'javascript:x'));
await ok('admin sets the after-request message', set(ref(db('adm'), 'shop/initNote'), 'بسبب كثرة الطلبات طبيعي يتأخر طلبك كم يوم'));
await no('student sets it', set(ref(db('j1'), 'shop/initNote'), 'x'));
await ok('admin: back to sent', update(ref(db('adm'), 'shopInitReq/i1/j1'), { st: 'sent', msg: null }));
await no('student takes back a sent request', update(ref(db('j1')), { 'shopInitReq/i1/j1': null, 'shopInitJoin/i1/j1': null }));
// the Telegram channel check
await ok('admin turns the channel check on', set(ref(db('adm'), 'shop/initTg'), { on: true, ch: 'akadmy6', bot: 'Six999t_Bot' }));
await no('bad channel name', set(ref(db('adm'), 'shop/initTg/ch'), 'x y'));
await no('student turns it off', set(ref(db('j4'), 'shop/initTg/on'), false));
await no('not checked by the bot: refused', ask('j4', 'i1'));
await seed('tgMember/j4', { id: 1, ok: false, at: now });
await no('bot found them not in the channel: refused', ask('j4', 'i1'));
await seed('tgMember/j4', { id: 1, ok: true, at: now - 3600000 });
await no('checked over 30 minutes ago: refused', ask('j4', 'i1'));
await seed('tgMember/j4', { id: 1, ok: true, at: now });
await ok('member checked just now: accepted', ask('j4', 'i1'));
await no('student marks themself a member', set(ref(db('j5'), 'tgMember/j5'), { id: 1, ok: true, at: now }));
await ok('student reads own check', get(ref(db('j4'), 'tgMember/j4')));
await no('student reads another check', get(ref(db('j5'), 'tgMember/j4')));
await no('student reads the codes', get(ref(db('j5'), 'tgLink')));
await no('student writes a code', set(ref(db('j5'), 'tgLink/abcdefghijklmnopqrst'), { u: 'j5', at: now }));
await no('student claims a Telegram id', set(ref(db('j5'), 'tgUsers/1'), 'j5'));
await ok('admin saves the bot token', set(ref(db('adm'), 'tgBotKey'), '123456789:' + 'A'.repeat(35)));
await no('a token that is not one', set(ref(db('adm'), 'tgBotKey'), 'hello'));
await no('student reads the token', get(ref(db('j5'), 'tgBotKey')));
await no('guest reads the token', get(ref(db(null), 'tgBotKey')));
await no('student writes the token', set(ref(db('j5'), 'tgBotKey'), '123456789:' + 'B'.repeat(35)));
await ok('admin turns it off', set(ref(db('adm'), 'shop/initTg/on'), false));
await ok('with the check off anyone can ask', ask('j5', 'i1'));
// a phone freed by the panel for more than one account
await ok('admin frees a phone', set(ref(db('adm'), 'deviceMulti/abcdefghijklmnop1234'), true));
await no('student frees a phone', set(ref(db('j5'), 'deviceMulti/abcdefghijklmnop5678'), true));
await no('bad phone id', set(ref(db('adm'), 'deviceMulti/x'), true));
await no('not true', set(ref(db('adm'), 'deviceMulti/abcdefghijklmnop1234'), 'yes'));
await ok('anyone reads it', get(ref(db(null), 'deviceMulti/abcdefghijklmnop1234')));
await ok('admin locks it again', set(ref(db('adm'), 'deviceMulti/abcdefghijklmnop1234'), null));
await ok('admin hides it', set(ref(db('adm'), 'shop/inits/i1/h'), true));
await no('ask for a hidden one', ask('j2', 'i1'));
await ok('admin shows it, ended', update(ref(db('adm'), 'shop/inits/i1'), { h: null, end: now - 1000 }));
await no('ask for an ended one', ask('j2', 'i1'));
await ok('admin deletes the initiative, its requests and counts', update(ref(db('adm')), { 'shop/inits/i1': null, 'shopInitJoin/i1': null, 'shopInitReq/i1': null }));

// study places
const spot = (by, extra) => Object.assign({ n: 'مكتبة الكرادة', t: 'lib', g: 'بغداد', lat: 33.30, lng: 44.43, by, at: now, addr: 'قرب ساحة كهرمانة', sex: 'all', h: { o: '08:00', c: '22:00', fri: true }, f: { wifi: true, power: true }, img: 'data:image/jpeg;base64,AAAA' }, extra || {});
await ok('student suggests a place', U('s1', { 'spotsPending/sp1': spot('s1'), 'spotsPendingImgs/sp1': 'data:image/jpeg;base64,BBBB' }));
await no('suggest as someone else', set(ref(db('s1'), 'spotsPending/sp2'), spot('s9')));
await no('place outside Iraq', set(ref(db('s1'), 'spotsPending/sp3'), spot('s1', { lat: 51.5, lng: -0.1 })));
await no('unknown place type', set(ref(db('s1'), 'spotsPending/sp4'), spot('s1', { t: 'bar' })));
await no('unknown feature', set(ref(db('s1'), 'spotsPending/sp5'), spot('s1', { f: { pool: true } })));
await no('bad hours', set(ref(db('s1'), 'spotsPending/sp6'), spot('s1', { h: { o: '8am', c: '22:00' } })));
await no('picture for another suggestion', set(ref(db('s2'), 'spotsPendingImgs/sp1x'), 'data:x'));
await ok('student reads own suggestion', get(ref(db('s1'), 'spotsPending/sp1')));
await no('another student reads it', get(ref(db('s2'), 'spotsPending/sp1')));
await no('student lists suggestions', get(ref(db('s1'), 'spotsPending')));
await no('student edits own suggestion', set(ref(db('s1'), 'spotsPending/sp1/n'), 'x'));
await no('student publishes a place', set(ref(db('s1'), 'spots/sp1'), spot('s1')));
await ok('admin approves', update(ref(db('adm')), { 'spots/sp1': spot('s1'), 'spotImgs/sp1': 'data:image/jpeg;base64,BBBB', 'spotsPending/sp1': null, 'spotsPendingImgs/sp1': null }));
await ok('guest reads places', get(ref(db(null), 'spots')));
await ok('student rates', set(ref(db('s2'), 'spotRates/sp1/s2'), { s: 5, c: 'هادئ وبيه مولدة', n: 'زهراء', at: TS }));
await no('rating out of range', set(ref(db('s2'), 'spotRates/sp1/s2'), { s: 9, n: 'زهراء', at: TS }));
await no('rating for someone else', set(ref(db('s2'), 'spotRates/sp1/s3'), { s: 1, n: 'x', at: TS }));
await no('rating a missing place', set(ref(db('s2'), 'spotRates/nope/s2'), { s: 3, n: 'x', at: TS }));
await ok('student is here', set(ref(db('s2'), 'spotHere/sp1/s2'), { n: 'زهراء', t: TS }));
await ok('student leaves', set(ref(db('s2'), 'spotHere/sp1/s2'), null));
await no('marks someone else here', set(ref(db('s2'), 'spotHere/sp1/s3'), { n: 'x', t: TS }));

// فضفضة
const vpost = (u, id, tx, m) => U(u, { ['vent/' + id]: { tx, m: m || 'sad', at: TS }, ['ventOwners/' + id]: u, ['ventLast/' + u]: TS });
await ok('student vents', vpost('v1', 'p1', 'تعبت من الدراسة وما أحس نفسي متقدم'));
await no('vents again at once', vpost('v1', 'p2', 'مرة ثانية'));
await no('post as someone else', U('v2', { 'vent/p3': { tx: 'كلام', m: 'sad', at: TS }, 'ventOwners/p3': 'v1', 'ventLast/v2': TS }));
await no('post with a name field', U('v2', { 'vent/p4': { tx: 'كلام عادي', m: 'sad', at: TS, name: 'علي' }, 'ventOwners/p4': 'v2', 'ventLast/v2': TS }));
await no('post with a bad word', vpost('v3', 'p5', 'انت شرموط'));
await no('post with a bad English word', vpost('v4', 'p6', 'what the FUCK'));
await ok('another student vents', vpost('v5', 'p7', 'خايف من الوزاري'));
await ok('students read posts', get(ref(db('v2'), 'vent')));
await no('guest reads posts', get(ref(db(null), 'vent')));
await no('students read who wrote', get(ref(db('v2'), 'ventOwners/p1')));
await ok('admin reads who wrote', get(ref(db('adm'), 'ventOwners/p1')));
await no('delete someone else\'s post', set(ref(db('v2'), 'vent/p1'), null));
await ok('delete own post', U('v5', { 'vent/p7': null, 'ventOwners/p7': null }));
const vrep = (u, rid, body) => U(u, { ['ventReplies/p1/' + rid]: Object.assign({ at: TS }, body), ['ventReplyOwners/p1/' + rid]: u, ['ventLastR/' + u]: TS, ['ventCount/p1/rc']: 1 });
await ok('ready-made reply', vrep('v2', 'r1', { k: 's1' }));
await no('reply again at once', U('v2', { 'ventReplies/p1/r2': { k: 'm1', at: TS }, 'ventReplyOwners/p1/r2': 'v2', 'ventLastR/v2': TS }));
await ok('written reply', U('v6', { 'ventReplies/p1/r3': { tx: 'الله يوفقك', at: TS }, 'ventReplyOwners/p1/r3': 'v6', 'ventLastR/v6': TS, 'ventCount/p1/rc': 2 }));
await no('reply with a bad word', U('v7', { 'ventReplies/p1/r4': { tx: 'يا منيوك', at: TS }, 'ventReplyOwners/p1/r4': 'v7', 'ventLastR/v7': TS }));
await ok('hug', U('v2', { 'ventReactOwners/p1/v2': 'hug', 'ventCount/p1/hug': 1 }));
await no('second reaction', U('v2', { 'ventReactOwners/p1/v2': 'pray', 'ventCount/p1/pray': 1 }));
await no('counter without reacting', set(ref(db('v8'), 'ventCount/p1/hug'), 2));
await ok('report', U('v8', { 'ventReports/p1/v8': true, 'ventCount/p1/rep': 1 }));
await no('report twice', U('v8', { 'ventReports/p1/v8': true, 'ventCount/p1/rep': 2 }));
await ok('filter alert', set(ref(db('v3'), 'ventAlerts/a1'), { u: 'v3', tx: 'انت شرموط', kind: 'sex', at: TS }));
await no('alert as someone else', set(ref(db('v3'), 'ventAlerts/a2'), { u: 'v1', tx: 'x', kind: 'bad', at: TS }));
await no('students read alerts', get(ref(db('v3'), 'ventAlerts')));
await ok('admin bans', set(ref(db('adm'), 'ventBan/v3'), true));
await no('banned student vents', vpost('v3', 'p8', 'كلام عادي جداً'));
await no('student wipes a post', U('v2', { 'vent/p1': null, 'ventReplies/p1': null, 'ventCount/p1': null }));
await ok('admin deletes a post with everything', U('adm', { 'vent/p1': null, 'ventOwners/p1': null, 'ventReplies/p1': null, 'ventReplyOwners/p1': null, 'ventCount/p1': null, 'ventReports/p1': null, 'ventReactOwners/p1': null }));

// صندوق الأفكار
const idea = (u, id, extra) => U(u, { ['ideas/' + id]: Object.assign({ t: 'وضع ليلي للمتجر', d: 'يكون أريح للعين', c: 'look', by: u, n: 'علي', st: 'new', v: 0, at: TS }, extra || {}), ['ideaLast/' + u]: TS });
await ok('student suggests', idea('i1', 'd1'));
await no('suggests again at once', idea('i1', 'd2'));
await no('suggestion as someone else', U('i2', { 'ideas/d3': { t: 'فكرة حلوة جداً', c: 'study', by: 'i1', n: 'x', st: 'new', v: 0, at: TS }, 'ideaLast/i2': TS }));
await no('starts with votes', idea('i3', 'd4', { v: 50 }));
await no('marks itself done', idea('i4', 'd5', { st: 'done' }));
await no('bad word in an idea', idea('i5', 'd6', { t: 'المدير شرموط' }));
await ok('vote', U('i2', { 'ideaVotes/d1/i2': true, 'ideaMine/i2/d1': true, 'ideas/d1/v': 1 }));
await no('vote twice', U('i2', { 'ideaVotes/d1/i2': true, 'ideas/d1/v': 2 }));
await no('count without voting', set(ref(db('i6'), 'ideas/d1/v'), 2));
await no('vote for someone else', U('i6', { 'ideaVotes/d1/i7': true, 'ideas/d1/v': 2 }));
await ok('take the vote back', U('i2', { 'ideaVotes/d1/i2': null, 'ideaMine/i2/d1': null, 'ideas/d1/v': 0 }));
await no('student sets the status', set(ref(db('i1'), 'ideas/d1/st'), 'done'));
await ok('admin answers', update(ref(db('adm'), 'ideas/d1'), { st: 'doing', r: 'فكرة حلوة، دا نشتغل عليها' }));
await no('author deletes after it moved on', set(ref(db('i1'), 'ideas/d1'), null));
await ok('guest cannot read ideas', assertFails(get(ref(db(null), 'ideas'))).then(() => true));

// complaints (شكاوي ومشاكل)
const cmp = (u, id, extra) => U(u, { ['complaints/' + u + '/' + id]: Object.assign({ uid: u, k: 'bug', t: 'الصفحة تعلك لمن أفتح المتجر', st: 'new', at: TS, n: 'علي', s: '1234', ver: 'abc', dev: 'Android', view: 'homeView' }, extra || {}), ['complaintLast/' + u]: TS });
await ok('student reports a problem', cmp('c1', 'a1'));
await ok('with an optional phone', cmp('c2', 'a1', { ph: '07701234567' }));
await ok('with a small photo', cmp('c3', 'a1', { img: 'data:image/jpeg;base64,/9j/4AAQ' }));
await no('a photo that is not a jpeg', cmp('c4', 'a1', { img: 'data:text/html;base64,AAAA' }));
await no('too short', cmp('c5', 'a1', { t: 'قصير' }));
await no('unknown kind', cmp('c6', 'a1', { k: 'xx' }));
await no('someone else name path', U('c7', { 'complaints/c1/a2': { uid: 'c1', k: 'bug', t: 'مشكلة من حساب ثاني', st: 'new', at: TS }, 'complaintLast/c7': TS }));
await no('uid does not match', U('c8', { 'complaints/c8/a1': { uid: 'c9', k: 'bug', t: 'مشكلة من حساب ثاني', st: 'new', at: TS }, 'complaintLast/c8': TS }));
await no('already answered on creation', cmp('c10', 'a1', { st: 'fixed' }));
await no('extra field', cmp('c11', 'a1', { x: 1 }));
await no('second one too soon', cmp('c1', 'a2'));
await ok('owner reads their own', get(ref(db('c1'), 'complaints/c1')));
await no('other student reads it', get(ref(db('c2'), 'complaints/c1')));
await no('student reads all', get(ref(db('c2'), 'complaints')));
await ok('admin reads all', get(ref(db('adm'), 'complaints')));
await no('student edits the status', set(ref(db('c1'), 'complaints/c1/a1/st'), 'fixed'));
await ok('student deletes their own (account deletion)', set(ref(db('c1'), 'complaints/c1/a1'), null));
await ok('student deletes their own throttle record', set(ref(db('c1'), 'complaintLast/c1'), null));
await no('student deletes someone else', set(ref(db('c2'), 'complaints/c3/a1'), null));
await seed('complaints/c1/a1', { uid: 'c1', k: 'bug', t: 'مشكلة جديدة للتجربة', st: 'new', at: TS });
await ok('admin answers', update(ref(db('adm'), 'complaints/c1/a1'), { st: 'fixed', r: 'انحلت بالتحديث' }));
await ok('admin deletes', set(ref(db('adm'), 'complaints/c1/a1'), null));
await no('guest cannot report', set(ref(db(null), 'complaints/g1/a1'), { uid: 'g1', k: 'bug', t: 'مشكلة بدون تسجيل دخول', st: 'new', at: TS }));

// notebook cloud backup
await ok('owner saves a notebook backup', set(ref(db('nb1'), 'noteBackup/nb1/n1'), { t: 'فيزياء', ts: TS, pg: 2, d: 'z:AAAA' }));
await ok('owner reads it back', get(ref(db('nb1'), 'noteBackup/nb1/n1')));
await no('another student reads it', get(ref(db('nb2'), 'noteBackup/nb1/n1')));
await ok('admin can read it (like everything)', get(ref(db('adm'), 'noteBackup/nb1/n1')));
await no('another student writes into it', set(ref(db('nb2'), 'noteBackup/nb1/n2'), { t: 'x', ts: TS, d: 'j:{}' }));
await no('a stranger without login writes', set(ref(db(null), 'noteBackup/nb1/n2'), { t: 'x', ts: TS, d: 'j:{}' }));
await no('data over 1.5 MB is refused', set(ref(db('nb1'), 'noteBackup/nb1/n3'), { t: 'x', ts: TS, d: 'a'.repeat(1500001) }));
await no('unknown field is refused', set(ref(db('nb1'), 'noteBackup/nb1/n4'), { t: 'x', ts: TS, d: 'j:{}', z: 1 }));
await no('missing data is refused', set(ref(db('nb1'), 'noteBackup/nb1/n5'), { t: 'x', ts: TS }));
await ok('owner deletes the backup', set(ref(db('nb1'), 'noteBackup/nb1/n1'), null));

// the panel's student file: one multi-path write changes the account and every copy of it, and logs it
await seed('users/ed1', { fullName: 'علي', email: 'ali@x.iq', phone: '07701234567', studentNumber: '111111', governorate: 'بغداد', grade: 'scientific', points: 100, balance: 5 });
await seed('pub/ed1', { n: 'علي', s: '111111', g: 'بغداد' });
await seed('leaderboard/ed1', { name: 'علي', points: 100, grade: 'scientific' });
await seed('numIndex/111111', 'ed1'); await seed('phoneIndex/07701234567', { e: 'ali@x.iq', u: 'ed1' });
await no('a student cannot read the audit log', get(ref(db('ed1'), 'auditLog')));
await no('a student cannot write the audit log', set(ref(db('ed1'), 'auditLog/x1'), { at: TS, k: 'userEdit' }));
await no('a student cannot change another student\'s name', update(ref(db('nb2'), 'users/ed1'), { fullName: 'مزوّر' }));
await ok('the admin edits name, number, phone, governorate, branch and points in one write', update(ref(db('adm')), {
  'users/ed1/fullName': 'علي حسين', 'users/ed1/studentNumber': '222222', 'users/ed1/phone': '07809999999', 'users/ed1/governorate': 'البصرة', 'users/ed1/grade': 'literary', 'users/ed1/points': 5000,
  'pub/ed1/n': 'علي حسين', 'pub/ed1/s': '222222', 'pub/ed1/g': 'البصرة', 'leaderboard/ed1/name': 'علي حسين', 'leaderboard/ed1/grade': 'literary', 'leaderboard/ed1/points': 5000,
  'numIndex/222222': 'ed1', 'numIndex/111111': null, 'phoneIndex/07809999999': { e: 'ali@x.iq', u: 'ed1' }, 'phoneIndex/07701234567': null,
  'auditLog/l1': { at: TS, by: { t: 'panel', e: 'panel.admin@iraqi-student-platform.app' }, k: 'userEdit', uid: 'ed1', num: '222222', name: 'علي حسين', ch: { fullName: ['علي', 'علي حسين'] } },
}));
await ok('the admin reads the audit log', get(ref(db('adm'), 'auditLog')));
await no('the admin cannot give a balance above the limit', update(ref(db('adm')), { 'users/ed1/balance': 100001 }));
await ok('the owner can still read their own record afterwards', get(ref(db('ed1'), 'users/ed1')));

// moderators
await seed('mods/m1', { on: true, p: { pubNews: true, delNews: true, delVent: true }, at: now, by: 'panel' });
await seed('mods/m2', { on: true, p: { pubNews: false, delNews: false, delVent: false }, at: now });
await seed('mods/m3', { on: false, p: { pubNews: true, delNews: true, delVent: true }, at: now });
await seed('news/900', { id: 900, title: 'قديم' }); await seed('news/901', { id: 901, title: 'قديم2' }); await seed('news/902', { id: 902, title: 'ثالث' });
await seed('vent/v1', { tx: 'نص طويل شوي', m: 'sad', at: now }); await seed('ventReplies/v1/r1', { tx: 'رد', at: now }); await seed('ventReplies/v1/r2', { tx: 'رد2', at: now });
await seed('ventOwners/v1', 'ed1');
await no('a student cannot make himself a moderator', set(ref(db('ed1'), 'mods/ed1'), { on: true, p: { delNews: true }, at: now }));
await no('a moderator cannot change own permissions', set(ref(db('m2'), 'mods/m2/p/delNews'), true));
await ok('the panel turns a moderator\'s frame off', set(ref(db('adm'), 'mods/m2/fx'), false));
await no('the frame switch must be true or false', set(ref(db('adm'), 'mods/m2/fx'), 'off'));
await no('a moderator cannot turn the frame back on', set(ref(db('m2'), 'mods/m2/fx'), true));
await ok('the panel turns it back on', set(ref(db('adm'), 'mods/m2/fx'), null));
await no('a moderator cannot switch himself on', set(ref(db('m3'), 'mods/m3/on'), true));
await ok('signed student reads mods', get(ref(db('ed1'), 'mods')));
await no('guest reads mods', get(ref(db(null), 'mods')));
await ok('admin promotes a moderator', set(ref(db('adm'), 'mods/m4'), { on: true, p: { pubNews: true, delNews: false, delVent: false }, at: now, by: 'panel' }));
await no('mods: unknown permission refused', set(ref(db('adm'), 'mods/m5'), { on: true, p: { banUsers: true }, at: now }));
await ok('admin removes a moderator', set(ref(db('adm'), 'mods/m4'), null));
await seed('notifications/900', { id: 900, title: 'x' });
await no('moderator without delNews cannot delete a notification', set(ref(db('m2'), 'notifications/900'), null));
await no('moderator cannot write a notification', set(ref(db('m1'), 'notifications/950'), { id: 950, title: 'x' }));
await ok('moderator deletes a news + notification + tombstone + log', U('m1', { 'notifications/900': null, 'news/900': null, 'newsGone/900': true, 'auditLog/a1': { at: TS, k: 'newsDel', by: { t: 'mod', u: 'm1', n: 'علي' }, id: 900 } }));
await ok('anyone reads tombstones', get(ref(db(null), 'newsGone')));
await no('moderator without delNews cannot delete news', set(ref(db('m2'), 'news/901'), null));
await no('switched-off moderator cannot delete news', set(ref(db('m3'), 'news/901'), null));
await no('student cannot delete news', set(ref(db('ed1'), 'news/901'), null));
await no('student cannot write a tombstone', set(ref(db('ed1'), 'newsGone/901'), true));
await no('moderator without delNews cannot write a tombstone', set(ref(db('m2'), 'newsGone/901'), true));
await no('moderator cannot edit a news', set(ref(db('m1'), 'news/901/title'), 'تعديل'));
await no('tombstone must be true', set(ref(db('m1'), 'newsGone/902'), 'x'));
await ok('moderator publishes a plain news', set(ref(db('m1'), 'news/' + now), { id: now, title: 'خبر المشرف', excerpt: 'نص', category: 'announcement', isUrgent: false, isPinned: false }));
await no('publishing with an old id', set(ref(db('m1'), 'news/' + (now - 9999999)), { id: now - 9999999, title: 'x' }));
await no('publishing urgent', set(ref(db('m1'), 'news/' + (now + 1)), { id: now + 1, title: 'x', isUrgent: true }));
await no('publishing pinned', set(ref(db('m1'), 'news/' + (now + 2)), { id: now + 2, title: 'x', isPinned: true }));
await no('publishing scheduled', set(ref(db('m1'), 'news/' + (now + 3)), { id: now + 3, title: 'x', publishAt: now + 99999 }));
await no('publishing as the bot', set(ref(db('m1'), 'news/' + (now + 4)), { id: now + 4, title: 'x', auto: 1 }));
await no('publishing without a title', set(ref(db('m1'), 'news/' + (now + 5)), { id: now + 5 }));
await no('moderator without pubNews cannot publish', set(ref(db('m2'), 'news/' + (now + 6)), { id: now + 6, title: 'x' }));
await no('publish over an existing news', set(ref(db('m1'), 'news/902'), { id: now, title: 'x' }));
await ok('moderator deletes a vent post and its replies', U('m1', { 'vent/v1': null, 'ventReplies/v1': null, 'auditLog/a2': { at: TS, k: 'ventDel', by: { t: 'mod', u: 'm1' } } }));
await seed('vent/v2', { tx: 'نص طويل شوي', m: 'sad', at: now }); await seed('ventReplies/v2/r1', { tx: 'رد', at: now });
await ok('moderator deletes a single reply', set(ref(db('m1'), 'ventReplies/v2/r1'), null));
await no('moderator without delVent cannot delete a post', set(ref(db('m2'), 'vent/v2'), null));
await no('moderator without delVent cannot delete replies', set(ref(db('m2'), 'ventReplies/v2'), null));
await no('moderator cannot read who wrote a post', get(ref(db('m1'), 'ventOwners/v2')));
await no('moderator cannot edit a vent post', set(ref(db('m1'), 'vent/v2/tx'), 'تعديل مزور مزور'));
await no('student cannot write a mod log entry', set(ref(db('ed1'), 'auditLog/a3'), { at: now, k: 'newsDel', by: { t: 'mod', u: 'ed1' } }));
await no('moderator log entry as someone else', set(ref(db('m1'), 'auditLog/a4'), { at: now, k: 'newsDel', by: { t: 'mod', u: 'zz' } }));
await no('moderator log entry with a fake time', set(ref(db('m1'), 'auditLog/a5'), { at: now - 99999, k: 'newsDel', by: { t: 'mod', u: 'm1' } }));
await no('moderator log entry of a made-up kind', set(ref(db('m1'), 'auditLog/a6'), { at: now, k: 'userEdit', by: { t: 'mod', u: 'm1' } }));
await no('moderator cannot read the log', get(ref(db('m1'), 'auditLog')));
await no('moderator cannot rewrite a log entry', set(ref(db('m1'), 'auditLog/a1'), { at: now, k: 'newsDel', by: { t: 'mod', u: 'm1' } }));
await ok('admin gives a moderator the push permission', set(ref(db('adm'), 'mods/m6'), { on: true, p: { pubNews: true, pushNews: true, delNews: false, delVent: false }, at: now }));
await no('a moderator cannot write the push gap (Worker only)', set(ref(db('m1'), 'modPushLast/m1'), now));
await no('a student cannot write the push gap', set(ref(db('ed1'), 'modPushLast/ed1'), now));
await no('a moderator cannot read push gaps', get(ref(db('m1'), 'modPushLast/m1')));
await no('a moderator cannot mark a news as pushed', set(ref(db('m1'), 'news/902/pushedAt'), now));

// the moderators' room
await seed('mods/r1', { on: true, p: { room: true }, at: now }); await seed('mods/r2', { on: true, p: { room: true }, at: now }); await seed('mods/r3', { on: true, p: { room: false, pubNews: true }, at: now }); await seed('mods/r4', { on: false, p: { room: true }, at: now });
await no('room: nobody enters while the admin switch is not set', set(ref(db('r1'), 'modRoom/members/r1'), { n: 'علي', at: now }));
await no('room: a moderator cannot flip the switch', set(ref(db('r1'), 'modRoom/cfg/on'), true));
await no('room: a student cannot flip the switch', set(ref(db('ed1'), 'modRoom/cfg/on'), true));
await ok('room: the admin switches the room on', set(ref(db('adm'), 'modRoom/cfg'), { on: true }));
await ok('room: any signed-in reads the switch', get(ref(db('ed1'), 'modRoom/cfg')));
await ok('room: a moderator with the permission joins', set(ref(db('r1'), 'modRoom/members/r1'), { n: 'علي', at: now }));
await no('room: joining as someone else', set(ref(db('r1'), 'modRoom/members/r2'), { n: 'x', at: now }));
await no('room: a moderator without the room permission cannot join', set(ref(db('r3'), 'modRoom/members/r3'), { n: 'x', at: now }));
await no('room: a switched-off moderator cannot join', set(ref(db('r4'), 'modRoom/members/r4'), { n: 'x', at: now }));
await no('room: a student cannot join', set(ref(db('ed1'), 'modRoom/members/ed1'), { n: 'x', at: now }));
await no('room: a student cannot read who is inside', get(ref(db('ed1'), 'modRoom/members')));
await no('room: a moderator without the permission cannot read it', get(ref(db('r3'), 'modRoom/members')));
await ok('room: a moderator inside reads who is inside', get(ref(db('r1'), 'modRoom/members')));
await no('room: a name that is too long', set(ref(db('r2'), 'modRoom/members/r2'), { n: 'x'.repeat(41), at: now }));
await ok('room: take mic seat 3', set(ref(db('r1'), 'modRoom/seats/3'), { u: 'r1', n: 'علي', at: now, m: false }));
await no('room: take a seat that is already taken', set(ref(db('r2'), 'modRoom/seats/3'), { u: 'r2', n: 'سارة', at: now }));
await no('room: sit for someone else', set(ref(db('r2'), 'modRoom/seats/4'), { u: 'r1', n: 'x', at: now }));
await no('room: a seat number out of range', set(ref(db('r2'), 'modRoom/seats/8'), { u: 'r2', n: 'x', at: now }));
await ok('room: the one sitting mutes himself', set(ref(db('r1'), 'modRoom/seats/3/m'), true));
await no('room: someone else changes my seat', set(ref(db('r2'), 'modRoom/seats/3/m'), false));
await no('room: giving my seat to someone else', set(ref(db('r1'), 'modRoom/seats/3'), { u: 'r2', n: 'x', at: now }));
await no('room: removing someone else\'s fresh seat', set(ref(db('r2'), 'modRoom/seats/3'), null));
await seed('modRoom/seats/5', { u: 'ghost', n: 'شبح', at: now - 200000 });
await ok('room: clearing a ghost seat (no heartbeat for 90 s)', set(ref(db('r2'), 'modRoom/seats/5'), null));
await ok('room: leaving my seat', set(ref(db('r1'), 'modRoom/seats/3'), null));
await ok('room: a message', set(ref(db('r1'), 'modRoom/chat/c1'), { u: 'r1', n: 'علي', tx: 'مرحبا', at: TS }));
await no('room: a message as someone else', set(ref(db('r2'), 'modRoom/chat/c2'), { u: 'r1', n: 'علي', tx: 'مزور', at: TS }));
await no('room: a message with a fake time', set(ref(db('r1'), 'modRoom/chat/c3'), { u: 'r1', n: 'علي', tx: 'x', at: now - 5000 }));
await no('room: a message that is too long', set(ref(db('r1'), 'modRoom/chat/c4'), { u: 'r1', n: 'علي', tx: 'x'.repeat(301), at: TS }));
await no('room: an empty message', set(ref(db('r1'), 'modRoom/chat/c5'), { u: 'r1', n: 'علي', tx: '', at: TS }));
await no('room: editing a message', set(ref(db('r1'), 'modRoom/chat/c1/tx'), 'تعديل'));
await no('room: a student cannot read the chat', get(ref(db('ed1'), 'modRoom/chat')));
await no('room: a student cannot write in the chat', set(ref(db('ed1'), 'modRoom/chat/c6'), { u: 'ed1', n: 'x', tx: 'x', at: TS }));
await ok('room: a moderator reads the chat', get(ref(db('r2'), 'modRoom/chat')));
await ok('room: signal an offer to another moderator', set(ref(db('r1'), 'modRoom/sig/r2/r1/k1'), { t: 'offer', d: 'v=0...', at: now }));
await no('room: signal as someone else', set(ref(db('r2'), 'modRoom/sig/r1/r1/k2'), { t: 'offer', d: 'v=0', at: now }));
await no('room: a bad signal type', set(ref(db('r1'), 'modRoom/sig/r2/r1/k3'), { t: 'hack', d: 'x', at: now }));
await no('room: a signal that is too big', set(ref(db('r1'), 'modRoom/sig/r2/r1/k4'), { t: 'ice', d: 'x'.repeat(8001), at: now }));
await ok('room: the receiver reads his signals', get(ref(db('r2'), 'modRoom/sig/r2')));
await no('room: a third moderator cannot read them', get(ref(db('r3'), 'modRoom/sig/r2')));
await no('room: the sender cannot read the receiver\'s box', get(ref(db('r1'), 'modRoom/sig/r2')));
await ok('room: the receiver clears a signal he has used', set(ref(db('r2'), 'modRoom/sig/r2/r1/k1'), null));
await ok('room: a moderator clears the chat when the room is empty', set(ref(db('r1'), 'modRoom/chat'), null));
await no('room: a student cannot clear the chat', set(ref(db('ed1'), 'modRoom/chat'), null));
await ok('room: the admin kicks someone off a seat', set(ref(db('adm'), 'modRoom/seats/6'), null));
// the room's manager
await seed('mods/g1', { on: true, p: { room: true, roomAdmin: true }, at: now }); await seed('mods/g2', { on: true, p: { room: false, roomAdmin: true }, at: now });
await ok('manager: the manager joins', set(ref(db('g1'), 'modRoom/members/g1'), { n: 'المدير', at: now, s: 1 }));
await ok('manager: locks the room', set(ref(db('g1'), 'modRoom/state/locked'), true));
await no('manager: an ordinary moderator cannot lock', set(ref(db('r2'), 'modRoom/state/locked'), false));
await no('manager: a student cannot lock', set(ref(db('ed1'), 'modRoom/state/locked'), false));
await no('manager: having roomAdmin without the room permission is not enough', set(ref(db('g2'), 'modRoom/state/locked'), false));
await no('manager: a new moderator cannot enter a locked room', set(ref(db('r2'), 'modRoom/members/r2'), { n: 'سارة', at: now, s: 2 }));
await ok('manager: someone already inside keeps beating (heartbeat) in a locked room', set(ref(db('r1'), 'modRoom/members/r1/at'), TS));
await ok('manager: the manager can still enter a locked room', set(ref(db('g1'), 'modRoom/members/g1'), { n: 'المدير', at: TS, s: 1 }));
await ok('manager: opens the room', set(ref(db('g1'), 'modRoom/state/locked'), false));
await ok('manager: now r2 enters', set(ref(db('r2'), 'modRoom/members/r2'), { n: 'سارة', at: now, s: 2 }));
await ok('manager: locks seat 4', set(ref(db('g1'), 'modRoom/lockSeat/4'), true));
await no('manager: a moderator cannot lock a seat', set(ref(db('r2'), 'modRoom/lockSeat/5'), true));
await no('manager: cannot sit on a locked seat', set(ref(db('r2'), 'modRoom/seats/4'), { u: 'r2', n: 'سارة', at: now }));
await ok('manager: sits on a free seat', set(ref(db('r2'), 'modRoom/seats/2'), { u: 'r2', n: 'سارة', at: now }));
await no('manager: lock seat with a bad value', set(ref(db('g1'), 'modRoom/lockSeat/6'), 'x'));
await ok('manager: unlocks the seat', set(ref(db('g1'), 'modRoom/lockSeat/4'), null));
await ok('manager: forces a mute on r2', set(ref(db('g1'), 'modRoom/muted/r2'), true));
await no('manager: r2 cannot lift his own forced mute', set(ref(db('r2'), 'modRoom/muted/r2'), null));
await ok('manager: everybody inside reads who is muted', get(ref(db('r1'), 'modRoom/muted')));
await ok('manager: takes r2 off the seat', set(ref(db('g1'), 'modRoom/seats/2'), null));
await ok('manager: silences r2', set(ref(db('g1'), 'modRoom/silenced/r2'), true));
await no('manager: a silenced one cannot sit', set(ref(db('r2'), 'modRoom/seats/2'), { u: 'r2', n: 'سارة', at: now }));
await no('manager: a silenced one cannot write in the chat', set(ref(db('r2'), 'modRoom/chat/s1'), { u: 'r2', n: 'سارة', tx: 'x', at: TS }));
await ok('manager: a silenced one can still leave', set(ref(db('r2'), 'modRoom/members/r2'), null));
await no('manager: a moderator cannot silence', set(ref(db('r1'), 'modRoom/silenced/r1'), true));
await ok('manager: lifts the silence', set(ref(db('g1'), 'modRoom/silenced/r2'), null));
await ok('manager: r2 comes back and talks again', set(ref(db('r2'), 'modRoom/members/r2'), { n: 'سارة', at: now, s: 3 }));
await ok('manager: kicks r2 (member removed + kicked mark)', U('g1', { 'modRoom/members/r2': null, 'modRoom/kicked/r2': TS }));
await no('manager: a kicked one cannot come back within 5 minutes', set(ref(db('r2'), 'modRoom/members/r2'), { n: 'سارة', at: now, s: 4 }));
await no('manager: a moderator cannot kick someone else', set(ref(db('r1'), 'modRoom/members/g1'), null));
await no('manager: a moderator cannot write the kick mark', set(ref(db('r1'), 'modRoom/kicked/g1'), TS));
await seed('modRoom/kicked/r2', now - 400000);
await ok('manager: after 5 minutes the kicked one may come back', set(ref(db('r2'), 'modRoom/members/r2'), { n: 'سارة', at: now, s: 5 }));
await ok('manager: the manager puts a fresh seat holder off the seat', (async () => { await seed('modRoom/seats/7', { u: 'r1', n: 'علي', at: now }); await set(ref(db('g1'), 'modRoom/seats/7'), null); })());
await no('manager: an ordinary moderator cannot remove a fresh seat', (async () => { await seed('modRoom/seats/7', { u: 'r1', n: 'علي', at: now }); await set(ref(db('r2'), 'modRoom/seats/7'), null); })());
await ok('manager: a mod writes a room log entry', set(ref(db('g1'), 'auditLog/ra1'), { at: TS, k: 'roomKick', by: { t: 'mod', u: 'g1' } }));
await no('manager: a student cannot write the log', set(ref(db('ed1'), 'auditLog/ra2'), { at: TS, k: 'roomKick', by: { t: 'mod', u: 'ed1' } }));
await no('manager: a student cannot read the control nodes', get(ref(db('ed1'), 'modRoom/silenced')));
await ok('manager: the admin sets the lock', set(ref(db('adm'), 'modRoom/state/locked'), false));
await ok('manager: the admin kicks', set(ref(db('adm'), 'modRoom/kicked/r1'), TS));
await ok('room: the admin switches the room off', set(ref(db('adm'), 'modRoom/cfg/on'), false));
await no('room: with the switch off a moderator is shut out', get(ref(db('r1'), 'modRoom/members')));
await ok('room: the admin gives the room permission to a moderator', set(ref(db('adm'), 'mods/r5'), { on: true, p: { room: true }, at: now }));
// notification switches of the account
await ok('npref: the owner saves the switches', set(ref(db('np1'), 'npref/np1'), { p: { tube: false, tg: false }, at: now, tm: 'math,physics', th: 'chem', ts: true }));
await ok('npref: the owner reads them', get(ref(db('np1'), 'npref/np1')));
await no('npref: someone else cannot read them', get(ref(db('np2'), 'npref/np1')));
await no('npref: someone else cannot write them', set(ref(db('np2'), 'npref/np1'), { p: {}, at: now }));
await no('npref: a guest cannot read them', get(ref(db(null), 'npref/np1')));
await no('npref: an unknown kind', set(ref(db('np1'), 'npref/np1'), { p: { hack: false }, at: now }));
await no('npref: a switch can only be "off" (true is not stored)', set(ref(db('np1'), 'npref/np1'), { p: { tube: true }, at: now }));
await no('npref: no time', set(ref(db('np1'), 'npref/np1'), { p: { tube: false } }));
await ok('npref: everything on (empty p) is stored as just the time', set(ref(db('np1'), 'npref/np1'), { p: {}, at: now }));
await no('npref: an extra field', set(ref(db('np1'), 'npref/np1'), { p: {}, at: now, x: 1 }));
await no('npref: a mute list that is too long', set(ref(db('np1'), 'npref/np1'), { p: {}, at: now, tm: 'a'.repeat(1501) }));
await ok('npref: nothing off is just an empty p', set(ref(db('np1'), 'npref/np1'), { p: { msg: false }, at: now }));
// account deletion: the owner can remove their whole node (found by the release audit)
await seed('noteBackup/dl1/n1', { t: 'x', ts: 1, d: 'abc' }); await seed('noteBackup/dl1/n2', { t: 'y', ts: 2, d: 'abc' });
await no('delete: another student cannot wipe my notes backup', set(ref(db('dl2'), 'noteBackup/dl1'), null));
await ok('delete: the owner wipes the whole notes backup in one write', set(ref(db('dl1'), 'noteBackup/dl1'), null));
await seed('chanReq/dl1/r1', { uid: 'dl1', k: 'tg', l: 'https://t.me/x', st: 'new', at: 1 });
await no('delete: another student cannot wipe my channel requests', set(ref(db('dl2'), 'chanReq/dl1'), null));
await ok('delete: the owner wipes all his channel requests', set(ref(db('dl1'), 'chanReq/dl1'), null));
await seed('sentFriendRequests/dl1/dl2', true);
await no('delete: another student cannot wipe my sent requests', set(ref(db('dl3'), 'sentFriendRequests/dl1'), null));
await ok('delete: the owner wipes the sent requests', set(ref(db('dl1'), 'sentFriendRequests/dl1'), null));
await seed('complaints/dl1/c1', { uid: 'dl1', t: 'شكوى', at: 1, st: 'new' });
await no('delete: another student cannot wipe my complaints', set(ref(db('dl2'), 'complaints/dl1'), null));
await ok('delete: the owner wipes all his complaints (the privacy page promises it)', set(ref(db('dl1'), 'complaints/dl1'), null));
await no('delete: writing a new note as someone else is still refused', set(ref(db('dl2'), 'noteBackup/dl1/n9'), { t: 'z', ts: 1, d: 'abc' }));
await ok('delete: the owner can still write a note', set(ref(db('dl1'), 'noteBackup/dl1/n9'), { t: 'z', ts: 1, d: 'abc' }));
await no('delete: the parent rule does not let the owner write a bad note (validation still applies)', set(ref(db('dl1'), 'noteBackup/dl1/n10'), { t: 'z', ts: 1, d: 'x'.repeat(1500001) }));
await ok('admin writes a tombstone', set(ref(db('adm'), 'newsGone/777'), true));

// news bot (أخبار تلكرام): only the admin (and the Worker, which is not stopped by rules) touches newsBot/*
await no('student reads the news bot data', get(ref(db('nb1'), 'newsBot/cfg')));
await no('student switches the news bot on', set(ref(db('nb1'), 'newsBot/cfg/on'), true));
await no('guest reads the news bot data', get(ref(db(null), 'newsBot/queue')));
await ok('admin switches the news bot on', set(ref(db('adm'), 'newsBot/cfg'), { on: true, th: 60 }));
await ok('admin adds a channel', set(ref(db('adm'), 'newsBot/chans/iraqedu'), { u: 'iraqedu', n: 'x', on: true, mode: 'review', since: TS }));
await ok('admin reads the held posts', get(ref(db('adm'), 'newsBot/queue')));
await no('student writes news', set(ref(db('nb1'), 'news/1'), { id: 1, title: 'x' }));

// channel requests (طلب إضافة قناة)
const CQ = (u, id, extra) => U(u, { ['chanReq/' + u + '/' + id]: Object.assign({ uid: u, k: 'tg', l: 'https://t.me/mr_ali_math', st: 'new', at: TS, n: 'علي' }, extra || {}), ['chanReqLast/' + u]: TS });
await ok('student requests a telegram channel', CQ('q1', 'a1'));
await ok('student requests a youtube channel', CQ('q3', 'a1', { k: 'yt', l: 'https://youtube.com/@teacher' }));
await no('two requests inside two minutes', CQ('q1', 'a2'));
await no('unknown kind', CQ('q4', 'a1', { k: 'fb' }));
await no('link too short', CQ('q5', 'a1', { l: 'x' }));
await no('someone else name path', U('q7', { 'chanReq/q1/a2': { uid: 'q1', k: 'tg', l: 'https://t.me/abc', st: 'new', at: TS }, 'chanReqLast/q7': TS }));
await no('already approved when created', CQ('q6', 'a1', { st: 'ok' }));
await ok('owner reads their own', get(ref(db('q1'), 'chanReq/q1')));
await no('other student reads it', get(ref(db('q2'), 'chanReq/q1')));
await no('student reads all', get(ref(db('q2'), 'chanReq')));
await ok('admin reads all', get(ref(db('adm'), 'chanReq')));
await no('student approves their own', set(ref(db('q1'), 'chanReq/q1/a1/st'), 'ok'));
await ok('admin approves', update(ref(db('adm'), 'chanReq/q1/a1'), { st: 'ok', r: 'تمت الإضافة' }));
await ok('student deletes their own', set(ref(db('q1'), 'chanReq/q1/a1'), null));
await ok('admin adds a telegram channel', set(ref(db('adm'), 'tgChannels/mr_ali_math'), { u: 'mr_ali_math', n: 'الأستاذ علي', s: 'رياضيات', o: 1 }));
await ok('student reads telegram channels', get(ref(db('q2'), 'tgChannels')));
await no('student adds a telegram channel', set(ref(db('q2'), 'tgChannels/x1'), { u: 'x1', n: 'x', o: 1 }));

// motivation plans and templates (تحفيز): everybody reads (the Worker reads them), only the admin writes
await ok('admin saves a plan', set(ref(db('adm'), 'motivPlans/p1'), { t: 'رجعتو من المدرسة؟', b: 'ارتاحوا وتغدوا', time: '14:30', mode: 'forever', start: '2026-10-07', wd: [6, 0, 1, 2, 3, 4], on: true, at: now }));
await no('student saves a plan', set(ref(db('m1'), 'motivPlans/p2'), { t: 'x', time: '14:30', mode: 'forever', start: '2026-10-07' }));
await ok('student reads the plans (the Worker has no sign-in)', get(ref(db('m1'), 'motivPlans')));
await ok('guest reads the plans', get(ref(db(null), 'motivPlans')));
await no('student edits a plan', set(ref(db('m1'), 'motivPlans/p1/on'), false));
await ok('admin pauses a plan', set(ref(db('adm'), 'motivPlans/p1/on'), false));
await ok('admin saves a template', set(ref(db('adm'), 'motivTemplates/t1'), { g: 'pm', t: 'قالبي', b: 'نص', time: '20:00' }));
await no('student saves a template', set(ref(db('m1'), 'motivTemplates/t2'), { g: 'pm', t: 'x' }));

// flights (رحلة الطالب الجوية)
const FL = (u, fid, extra) => ({ f: fid, s: TS, du: 5400000, oa: 30.5, oo: 47.8, da: 33.3, do: 44.4, on: 'البصرة', dn: 'بغداد', sty: 'modern', sh: true, ...(extra || {}) });
const GR = (extra) => ({ oa: 30.5, oo: 47.8, da: 33.3, do: 44.4, on: 'البصرة', dn: 'بغداد', s: TS, du: 5400000, sty: 'modern', n: 142, ...(extra || {}) });
const startFlight = (u, fid, cells, extra, grid) => U(u, Object.assign({ ['flightActive/' + u]: FL(u, fid, extra), ['flightLast/' + u]: TS, ['flightOwners/' + fid]: u }, ...cells.map((c) => ({ ['flightGrid/' + c + '/' + fid]: GR(grid) }))));
await ok('start a shared flight', startFlight('f1', 'aaaa1111bbb', ['30_56', '30_55']));
await ok('another student reads the grid', get(ref(db('f2'), 'flightGrid/30_56')));
await no('guest reads the grid', get(ref(db(null), 'flightGrid/30_56')));
await ok('student reads their own running flight', get(ref(db('f1'), 'flightActive/f1')));
await no('another student reads it', get(ref(db('f2'), 'flightActive/f1')));
await no('another student reads who owns a flight', get(ref(db('f2'), 'flightOwners/aaaa1111bbb')));
await ok('owner reads the owner record', get(ref(db('f1'), 'flightOwners/aaaa1111bbb')));
await no('second flight while one is running', startFlight('f1', 'cccc2222ddd', ['30_56']));
await no('a flight in someone else name', U('f3', { ['flightActive/f4']: FL('f4', 'eeee3333fff'), ['flightLast/f4']: TS, ['flightOwners/eeee3333fff']: 'f4' }));
await no('claiming someone else flight id', startFlight('f5', 'aaaa1111bbb', ['30_56']));
await no('flight shorter than a minute', startFlight('f6', 'gggg4444hhh', ['30_56'], { du: 1000 }, { du: 1000 }));
await no('flight longer than 12 hours', startFlight('f7', 'gggg5555hhh', ['30_56'], { du: 50000000 }, { du: 50000000 }));
await no('latitude out of range', startFlight('f8', 'gggg6666hhh', ['30_56'], { oa: 120 }, { oa: 120 }));
await no('bad flight id', startFlight('f9', 'AB', ['30_56']));
await no('unknown field on the grid record', startFlight('f10', 'gggg7777hhh', ['30_56'], {}, { uid: 'f10' }));
await no('bad style', startFlight('f11', 'gggg8888hhh', ['30_56'], { sty: 'big' }, { sty: 'big' }));
await no('bad cell name', startFlight('f12', 'gggg9999hhh', ['xx']));
await no('grid record that does not match the running flight', U('f13', { ['flightActive/f13']: FL('f13', 'iiii1111jjj'), ['flightLast/f13']: TS, ['flightOwners/iiii1111jjj']: 'f13', ['flightGrid/30_56/iiii1111jjj']: GR({ du: 3600000 }) }));
await no('a start time that is not the server time', U('f14', { ['flightActive/f14']: FL('f14', 'kkkk1111lll', { s: 5 }), ['flightLast/f14']: TS, ['flightOwners/kkkk1111lll']: 'f14' }));
await no('student edits the shared record', set(ref(db('f2'), 'flightGrid/30_56/aaaa1111bbb/du'), 60000));
await no('another student deletes a running flight', set(ref(db('f2'), 'flightGrid/30_56/aaaa1111bbb'), null));
await ok('owner cancels', U('f1', { 'flightActive/f1': null, 'flightGrid/30_56/aaaa1111bbb': null, 'flightGrid/30_55/aaaa1111bbb': null, 'flightOwners/aaaa1111bbb': null }));
await seed('flightOwners/old1old1old', 'f20'); await seed('flightGrid/30_56/old1old1old', { oa: 30.5, oo: 47.8, da: 33.3, do: 44.4, on: 'x', dn: 'y', s: now - 86400000, du: 3600000, sty: 'modern', n: 111 });
await ok('anyone cleans up a long-finished flight', set(ref(db('f21'), 'flightGrid/30_56/old1old1old'), null));
await ok('a solo flight needs no public record', U('f30', { 'flightActive/f30': FL('f30', 'solo1solo1s', { sh: false }), 'flightLast/f30': TS }));
await ok('finished flight goes to my history', U('f30', { 'flightHistory/f30/solo1solo1s': { oa: 30.5, oo: 47.8, da: 33.3, do: 44.4, on: 'البصرة', dn: 'بغداد', s: now, du: 5400000, dist: 459, st: 'done', sty: 'modern', sh: false }, 'flightActive/f30': null }));
await ok('read my history', get(ref(db('f30'), 'flightHistory/f30')));
await no('read someone else history', get(ref(db('f31'), 'flightHistory/f30')));
await no('history with a distance that cannot be', set(ref(db('f30'), 'flightHistory/f30/x1x1x1x1x'), { oa: 1, oo: 1, da: 2, do: 2, on: 'a', dn: 'b', s: now, du: 100000, dist: 99999, st: 'done' }));
await no('history written for someone else', set(ref(db('f31'), 'flightHistory/f30/y1y1y1y1y'), { oa: 1, oo: 1, da: 2, do: 2, on: 'a', dn: 'b', s: now, du: 100000, dist: 10, st: 'done' }));
await ok('delete all my history (account deletion)', (async () => { await seed('flightHistory/f40/z1z1z1z1z', { oa: 1, oo: 1, da: 2, do: 2, on: 'a', dn: 'b', s: now, du: 100000, dist: 10, st: 'done' }); return set(ref(db('f40'), 'flightHistory/f40'), null); })());
await no('delete someone else whole history', set(ref(db('f41'), 'flightHistory/f40'), null));

// ----- studyLog: جلساتي -----
const sl = (m, ago = 0, k = 'room') => ({ k, s: now - ago - m * 60000 - 1000, e: now - ago, m, p: Math.floor(m / 10) });
await ok('a finished session goes to my log', set(ref(db('s10'), 'studyLog/s10/0abcdefgh1234'), sl(50)));
await ok('read my log', get(ref(db('s10'), 'studyLog/s10')));
await no('read someone else log', get(ref(db('s11'), 'studyLog/s10')));
await no('a line written for someone else', set(ref(db('s11'), 'studyLog/s10/0abcdefgh9999'), sl(50)));
await no('change a line', set(ref(db('s10'), 'studyLog/s10/0abcdefgh1234'), sl(90)));
await no('more minutes than the time it took', set(ref(db('s10'), 'studyLog/s10/0abcdefgh5555'), { k: 'room', s: now - 10 * 60000, e: now, m: 50, p: 5 }));
await no('a session that ends tomorrow', set(ref(db('s10'), 'studyLog/s10/0abcdefgh6666'), sl(50, -86400000)));
await no('a line with something extra', set(ref(db('s10'), 'studyLog/s10/0abcdefgh7777'), { ...sl(25), x: 1 }));
await no('a bad timer name', set(ref(db('s10'), 'studyLog/s10/0abcdefgh8888'), sl(25, 0, 'Room!')));
await no('more than 720 minutes', set(ref(db('s10'), 'studyLog/s10/0abcdefgh8889'), sl(800)));
await ok('a line with its subject', set(ref(db('s10'), 'studyLog/s10/0abcdefgh2222'), { ...sl(30), sub: 'الرياضيات' }));
await no('an empty subject', set(ref(db('s10'), 'studyLog/s10/0abcdefgh3333'), { ...sl(30), sub: '' }));
await no('a subject too long', set(ref(db('s10'), 'studyLog/s10/0abcdefgh4444'), { ...sl(30), sub: 'م'.repeat(41) }));
await no('a subject that is not text', set(ref(db('s10'), 'studyLog/s10/0abcdefgh4445'), { ...sl(30), sub: 5 }));
await no('a made-up session 3 days ago', set(ref(db('s10'), 'studyLog/s10/0abcdefgh7778'), sl(120, 3 * 86400000)));
await ok('a session from yesterday (the phone was offline)', set(ref(db('s10'), 'studyLog/s10/0abcdefgh7779'), sl(120, 86400000)));
await ok('delete one line of mine', set(ref(db('s10'), 'studyLog/s10/0abcdefgh1234'), null));
await ok('delete all my log (account deletion)', (async () => { await seed('studyLog/s12/0abcdefgh1111', sl(30)); return set(ref(db('s12'), 'studyLog/s12'), null); })());
await no('delete someone else whole log', (async () => { await seed('studyLog/s13/0abcdefgh1111', sl(30)); return set(ref(db('s14'), 'studyLog/s13'), null); })());
await ok('delete my history entry', set(ref(db('f30'), 'flightHistory/f30/solo1solo1s'), null));
await ok('admin reads flights', get(ref(db('adm'), 'flightGrid')));

// voice calls
await seed('blockedUsers/k9/k1', true);
await ok('caller opens a call', set(ref(db('k1'), 'calls/k1_k2'), { id: 'c1', from: 'k1', to: 'k2', at: TS, st: 'ring' }));
await ok('caller writes the offer', update(ref(db('k1'), 'calls/k1_k2'), { offer: { sdp: 'v=0', type: 'offer', v: 1 } }));
await ok('caller writes a candidate', set(ref(db('k1'), 'calls/k1_k2/oc/x1'), { candidate: 'candidate:1 1 udp 1 1.2.3.4 5 typ host', sdpMid: '0', sdpMLineIndex: 0 }));
await ok('caller rings', set(ref(db('k1'), 'callRing/k2/k1'), { id: 'c1', n: 'علي', at: TS }));
await no('ring as someone else', set(ref(db('k3'), 'callRing/k2/k1'), { id: 'c1', n: 'x', at: TS }));
await no('ring someone who blocked you', set(ref(db('k1'), 'callRing/k9/k1'), { id: 'c2', n: 'x', at: TS }));
await no('ring yourself', set(ref(db('k1'), 'callRing/k1/k1'), { id: 'c2', n: 'x', at: TS }));
await ok('callee reads the ring', get(ref(db('k2'), 'callRing/k2')));
await no('others read the ring', get(ref(db('k3'), 'callRing/k2')));
await ok('callee reads the call', get(ref(db('k2'), 'calls/k1_k2')));
await no('others read the call', get(ref(db('k3'), 'calls/k1_k2')));
await no('others write into the call', update(ref(db('k3'), 'calls/k1_k2'), { st: 'end' }));
await ok('callee answers', update(ref(db('k2'), 'calls/k1_k2'), { answer: { sdp: 'v=0', type: 'answer', v: 1 }, st: 'on' }));
await ok('callee clears the ring', set(ref(db('k2'), 'callRing/k2/k1'), null));
await ok('mute flag', set(ref(db('k2'), 'calls/k1_k2/mute/k2'), true));
await no('call for another pair', set(ref(db('k1'), 'calls/k1_k2'), { id: 'c3', from: 'k1', to: 'k5', at: TS, st: 'ring' }));
await no('huge sdp', update(ref(db('k1'), 'calls/k1_k2'), { offer: { sdp: 'x'.repeat(20001), type: 'offer', v: 2 } }));
await ok('hang up', update(ref(db('k2'), 'calls/k1_k2'), { st: 'end', by: 'k2' }));

// bans by account and phone, one account per phone
const DEV = 'abcdefghij0123456789', DEV2 = 'zzzzzzzzzz0123456789';
await ok('claim a phone', set(ref(db('o1'), 'deviceOwners/' + DEV), 'o1'));
await ok('anyone reads a phone owner', get(ref(db(null), 'deviceOwners/' + DEV)));
await no('take a claimed phone', set(ref(db('o2'), 'deviceOwners/' + DEV), 'o2'));
await seed('users/o1', { fullName: 'o1' });
await no('free a phone yourself', set(ref(db('o1'), 'deviceOwners/' + DEV), null));
await no('claim for someone else', set(ref(db('o2'), 'deviceOwners/' + DEV2), 'o1'));
await no('bad phone id', set(ref(db('o2'), 'deviceOwners/BAD'), 'o2'));
await ok('panel frees a phone', set(ref(db('adm'), 'deviceOwners/' + DEV), null));
await no('student bans someone', set(ref(db('o1'), 'bannedUsers/o2'), { reason: 'x', at: TS }));
await ok('panel bans', set(ref(db('adm'), 'bannedUsers/o2'), { reason: 'سب', at: TS }));
await ok('panel marks a ban and a cheater', U('adm', { 'marks/o2/b': 0, 'marks/o1/c': true }));
await ok('students see the marks', get(ref(db('o1'), 'marks')));
await no('guests see the marks', get(ref(db(null), 'marks')));
await no('a student marks another', set(ref(db('o1'), 'marks/o2/c'), true));
await no('a student takes his mark off', set(ref(db('o1'), 'marks/o1/c'), null));
await no('a mark with the reason in it', set(ref(db('adm'), 'marks/o2/reason'), 'x'));
await no('nothing to be done yet', set(ref(db('o1'), 'timerStop/o1/done'), TS));
await ok('panel ends a timer', set(ref(db('adm'), 'timerStop/o1'), { at: TS, m: 'مؤقتين' }));
await ok('he reads the order', get(ref(db('o1'), 'timerStop/o1')));
await no('others read the order', get(ref(db('o2'), 'timerStop/o1')));
await no('he writes an order', set(ref(db('o2'), 'timerStop/o2'), { at: TS, m: 'x' }));
await no('he drops the order', set(ref(db('o1'), 'timerStop/o1'), null));
await no('another answers it', set(ref(db('o2'), 'timerStop/o1/done'), TS));
await ok('he answers it', set(ref(db('o1'), 'timerStop/o1/done'), TS));
await no('he answers it twice', set(ref(db('o1'), 'timerStop/o1/done'), TS));
await ok('panel sees the answers', get(ref(db('adm'), 'timerStop')));
// fair play: the ranking can't grow faster than 14 hours a day
{
    // (the clock rule is kept out of the way here: the last stamp is two days back before each write)
    const d = 86400000, K = 'leaderboard/fp1/wm/2026-12-26', grow = async (v, k = K) => { await seed('leaderboard/fp1/wt', now - 2 * d); return U('fp1', { [k]: v, 'leaderboard/fp1/wt': { '.sv': 'timestamp' } }); };
    await seed('leaderboard/fp1', { wm: { '2026-12-26': 800, '2026-12-19': 5000 }, sm: { '2026-12': 800 }, wt: now - 2 * d });
    await ok('no start known: as before', grow(1100));
    await no('a student sets the start', set(ref(db('fp1'), 'lbCap/2026-12-26'), 1));
    await ok('panel sets the starts', update(ref(db('adm'), 'lbCap'), { '2026-12-26': now - 0.5 * d, '2027-01-02': now + 6.5 * d, '2026-12': now - 25 * d }));
    await ok('half a day in: up to 21 hours', grow(1250));
    await no('more than has passed', grow(1300));
    await ok('taken away', grow(1000));
    await seed('leaderboard/fp1/wt', now - 2 * d);
    await ok('an older week stays', U('fp1', { 'leaderboard/fp1/wm/2026-12-19': 5000, 'leaderboard/fp1/wm/2026-12-26': 1100, 'leaderboard/fp1/wt': { '.sv': 'timestamp' } }));
    await no('next week filled now', grow(60, 'leaderboard/fp1/wm/2027-01-02'));
    await ok('the month', grow(1100, 'leaderboard/fp1/sm/2026-12'));
    await ok('panel is not limited', set(ref(db('adm'), K), 5000));
    await no('student reads the scores', get(ref(db('fp1'), 'cheatScore')));
    await no('student writes his score', set(ref(db('fp1'), 'cheatScore/fp1'), null));
    await no('student reads the watch', get(ref(db('fp1'), 'cheatWatch')));
}
// fair play: ranking minutes can't run faster than the clock (LB_CLOCK), points have a 24-hour limit (P_DAY)
{
    const TSc = { '.sv': 'timestamp' }, W = 'leaderboard/ck1/wm/2026-12-26', M = 'leaderboard/ck1/sm/2026-12';
    await seed('leaderboard/ck1', { wm: { '2026-12-26': 100 }, sm: { '2026-12': 100 } });
    await ok('an old app (no stamp) still adds minutes until 3 Jan', set(ref(db('ck1'), W), 110));
    await no('more than LB_FIRST with no stamp yet', U('ck1', { [W]: 300, [M]: 300, 'leaderboard/ck1/wt': TSc }));
    await ok('first write after the change: up to LB_FIRST', U('ck1', { [W]: 280, [M]: 280, 'leaderboard/ck1/wt': TSc }));
    await no('right after: more minutes at once', U('ck1', { [W]: 290, 'leaderboard/ck1/wt': TSc }));
    await no('a stamp that is not the server time', set(ref(db('ck1'), 'leaderboard/ck1/wt'), now - 3600000));
    await seed('leaderboard/ck1/wt', now - 30 * 60000);
    await no('40 minutes after 30 passed', U('ck1', { [W]: 320, [M]: 320, 'leaderboard/ck1/wt': TSc }));
    await ok('30 minutes after 30 passed (week and month together)', U('ck1', { [W]: 310, [M]: 310, 'leaderboard/ck1/wt': TSc }));
    await ok('taking minutes away needs no stamp', set(ref(db('ck1'), W), 300));
    await ok('the panel is not tied to the clock', set(ref(db('adm'), W), 900));
    await ok('anyone can see the stamp (the scan asks by it)', get(ref(db(null), 'leaderboard/ck1/wt')));

    const P = (o) => U('pd1', Object.fromEntries(Object.entries(o).map(([k, v]) => ['users/pd1/' + k, v])));
    const again = (o) => seed('users/pd1/pAt', now - 60000).then(() => P(o));
    await seed('users/pd1', { points: 100, pAt: 0 });
    await ok('an old app (no day window) still earns until 3 Jan', P({ points: 300, pAt: now }));
    await seed('users/pd1', { points: 100, pAt: 0 });
    await no('a window that does not start at server time', P({ points: 300, pAt: now, pw: now - 1000, pn: 200 }));
    await no('a window count that lies', P({ points: 300, pAt: now, pw: TSc, pn: 50 }));
    await ok('earn 200: the window starts', P({ points: 300, pAt: now, pw: TSc, pn: 200 }));
    let pw = 0;
    await env.withSecurityRulesDisabled(async (c) => { pw = (await get(ref(c.database(), 'users/pd1/pw'))).val(); });
    await no('start a new window before a day', again({ points: 500, pAt: now, pw: TSc, pn: 200 }));
    await ok('earn in the same window', again({ points: 500, pAt: now, pw, pn: 400 }));
    await no('lower the window count by itself', set(ref(db('pd1'), 'users/pd1/pn'), 0));
    await seed('users/pd1/pn', 1400);
    await no('past 1500 in a day', again({ points: 700, pAt: now, pw, pn: 1600 }));
    await ok('up to 1500 in a day', again({ points: 600, pAt: now, pw, pn: 1500 }));
    await ok('spending is not counted', set(ref(db('pd1'), 'users/pd1/points'), 100));
    await seed('users/pd1/pw', now - 25 * 3600000);
    await ok('a day later a new window starts', again({ points: 300, pAt: now, pw: TSc, pn: 200 }));
    await seed('users/pd2', { points: 100, pAt: 0, pw: now - 3600000, pn: 4300 });
    await seed('premium/pd2', { at: now, until: now + 86400000 });
    await ok('premium: up to 4500 in a day', U('pd2', { 'users/pd2/points': 300, 'users/pd2/pAt': now, 'users/pd2/pn': 4500 }));
    await ok('the panel is not limited', set(ref(db('adm'), 'users/pd1/points'), 99999));
}
await no('nothing to be seen yet', set(ref(db('o1'), 'warns/o1/seen'), TS));
await ok('panel warns', set(ref(db('adm'), 'warns/o1'), { at: TS, k: 'zero', m: 'x', n: 2, u: { day: '2026-12-26', dMin: -5 } }));
await ok('he reads his warning', get(ref(db('o1'), 'warns/o1')));
await no('others read it', get(ref(db('o2'), 'warns/o1')));
await no('he drops it', set(ref(db('o1'), 'warns/o1'), null));
await ok('he saw it', set(ref(db('o1'), 'warns/o1/seen'), TS));
{
    const A = (uid, o = {}) => ({ uid, at: TS, k: 'warn', t: 'ما غشيت والله', st: 'new', ...o }), nob = env.unauthenticatedContext().database();
    await no('appeal for someone else', set(ref(db('o2'), 'appeals/o1'), A('o1')));
    await no('appeal already accepted', set(ref(db('o1'), 'appeals/o1'), A('o1', { st: 'ok' })));
    await no('appeal too long', set(ref(db('o1'), 'appeals/o1'), A('o1', { t: 'x'.repeat(501) })));
    await ok('appeal', set(ref(db('o1'), 'appeals/o1'), A('o1')));
    await no('two in a day', set(ref(db('o1'), 'appeals/o1'), A('o1')));
    await no('he accepts it himself', set(ref(db('o1'), 'appeals/o1/st'), 'ok'));
    await ok('panel answers', update(ref(db('adm'), 'appeals/o1'), { st: 'no', re: 'راجعنا' }));
    await ok('he reads the answer', get(ref(db('o1'), 'appeals/o1')));
    await no('others read it', get(ref(db('o2'), 'appeals/o1')));
    const dev = 'fairplaydevice000001';
    await no('a phone that is not banned', set(ref(nob, 'appeals/' + dev), A('o5', { k: 'ban' })));
    await seed('bannedDevices/' + dev, { uid: 'o5' });
    await no('a banned phone for another account', set(ref(nob, 'appeals/' + dev), A('o1', { k: 'ban' })));
    await ok('a banned phone', set(ref(nob, 'appeals/' + dev), A('o5', { k: 'ban' })));
    await no('nobody reads it', get(ref(nob, 'appeals/' + dev)));
}
await ok('the app reports two timers', U('o1', { 'tamper/two1': { u: 'o1', k: 'two_timers', at: TS, d: 'شناشيل + غرفتي' }, 'tamperLast/o1': TS }));
await ok('banned student reads own ban', get(ref(db('o2'), 'bannedUsers/o2')));
await no('others read the ban', get(ref(db('o1'), 'bannedUsers/o2')));
await ok('banned student reports own phone', set(ref(db('o2'), 'bannedDevices/' + DEV2), { uid: 'o2', at: TS }));
await no('unbanned student bans a phone', set(ref(db('o1'), 'bannedDevices/' + DEV), { uid: 'o1', at: TS }));
await no('banned student clears own phone', set(ref(db('o2'), 'bannedDevices/' + DEV2), null));
await ok('guest reads a phone ban', get(ref(db(null), 'bannedDevices/' + DEV2)));
await ok('panel lifts a phone ban', set(ref(db('adm'), 'bannedDevices/' + DEV2), null));
await ok('student records own phone', set(ref(db('o1'), 'users/o1/dev/' + DEV), TS));

// open writes stay small
await ok('device ping', update(ref(db(null), 'devices/d123'), { last: Date.now(), gov: 'baghdad', installed: false, push: 'default', app: 'web', member: 0 }));
await no('device ping with junk', update(ref(db(null), 'devices/d124'), { last: Date.now(), junk: 'x'.repeat(5000) }));
await no('student reads error log', get(ref(db('u1'), 'errors')));
await no('guest reads error log', get(ref(db(null), 'errors')));
await ok('admin reads error log', get(ref(db('adm'), 'errors')));
await ok('error report', set(ref(db(null), 'errors/e1'), { msg: 'TypeError', src: 'app.js', line: 1, col: 2, stack: 'at x', first: 1, n: 1, last: 2, view: 'homeView', dev: 'Android', ver: 'abc' }));
await no('error report with junk', set(ref(db(null), 'errors/e2'), { msg: 'x', n: 1, blob: 'x'.repeat(5000) }));
await no('huge stack', set(ref(db(null), 'errors/e3'), { msg: 'x', n: 1, stack: 'x'.repeat(5000) }));

// chats: only your own messages
await ok('send a message', set(ref(db('c1'), 'privateChats/c1_c2/messages/1'), { id: 1, from: 'c1', to: 'c2', text: 'هلو', createdAt: 1 }));
await ok('send a room invite message', set(ref(db('c1'), 'privateChats/c1_c2/messages/7'), { id: 7, from: 'c1', to: 'c2', createdAt: 7, type: 'room', text: 'دعاك لغرفة دراسة: x', rid: 'abc12345', rt: 'x' }));
await no('an unknown message type', set(ref(db('c1'), 'privateChats/c1_c2/messages/8'), { id: 8, from: 'c1', to: 'c2', createdAt: 8, type: 'zzz', text: 'x' }));
await ok('remove the invite message', set(ref(db('c1'), 'privateChats/c1_c2/messages/7'), null));
await no('message in the other one\'s name', set(ref(db('c1'), 'privateChats/c1_c2/messages/2'), { id: 2, from: 'c2', to: 'c1', text: 'x', createdAt: 2 }));
await no('edit the other one\'s message', set(ref(db('c2'), 'privateChats/c1_c2/messages/1/text'), 'x'));
await no('delete the other one\'s message', set(ref(db('c2'), 'privateChats/c1_c2/messages/1'), null));
await ok('edit own message', set(ref(db('c1'), 'privateChats/c1_c2/messages/1/text'), 'هلو شلونك'));
await ok('hide for me', set(ref(db('c2'), 'privateChats/c1_c2/deletedFor/c2/1'), true));
await no('hide for the other one', set(ref(db('c2'), 'privateChats/c1_c2/deletedFor/c1/1'), true));
await ok('own read receipt', set(ref(db('c2'), 'privateChats/c1_c2/readReceipts/c2'), 5));
await no('the other one\'s read receipt', set(ref(db('c2'), 'privateChats/c1_c2/readReceipts/c1'), 5));
await no('outsider writes', set(ref(db('c3'), 'privateChats/c1_c2/messages/3'), { id: 3, from: 'c3', text: 'x' }));
await no('outsider reads', get(ref(db('c3'), 'privateChats/c1_c2')));
await ok('delete own message', set(ref(db('c1'), 'privateChats/c1_c2/messages/1'), null));

// deleting my account
await seed('users/z1', { fullName: 'زيد', points: 50, balance: 3 });
await seed('friends/z1/z2', { name: 'x' }); await seed('friends/z2/z1', { name: 'زيد' });
await seed('userChats/z1/z2', { lastMessage: 'x' }); await seed('userChats/z2/z1', { lastMessage: 'x' });
await seed('shopMine/z1/o1', true); await seed('deviceOwners/zzzzzzzzzzzzzzzz1111', 'z1');
await ok('delete my record', set(ref(db('z1'), 'users/z1'), null));
await no('delete someone else record', set(ref(db('z2'), 'users/z3'), null));
await no('replace my record wholesale', set(ref(db('z2'), 'users/z2'), { points: 999999 }));
await ok('delete my friends list', set(ref(db('z1'), 'friends/z1'), null));
await ok('remove me from a friend list', set(ref(db('z1'), 'friends/z2/z1'), null));
await ok('delete my inbox', set(ref(db('z1'), 'userChats/z1'), null));
await ok('remove me from their inbox', set(ref(db('z1'), 'userChats/z2/z1'), null));
await ok('delete my order list', set(ref(db('z1'), 'shopMine/z1'), null));
await ok('free my phone', set(ref(db('z1'), 'deviceOwners/zzzzzzzzzzzzzzzz1111'), null));
await seed('deviceOwners/zzzzzzzzzzzzzzzz2222', 'z2');
await no('free someone else phone', set(ref(db('z1'), 'deviceOwners/zzzzzzzzzzzzzzzz2222'), null));

// ----- التحديات (challenges) -----
{
    const C = { t: '4 أيام متواصلة', p: 'رزمة ورق', k: 'streak', n: 4, m: 30, s: now - 86400000, at: now };
    await ok('admin posts a challenge', set(ref(db('adm'), 'chal/c1'), C));
    await no('student posts a challenge', set(ref(db('u1'), 'chal/c2'), C));
    await no('challenge with an unknown kind', set(ref(db('adm'), 'chal/c3'), { ...C, k: 'magic' }));
    await no('challenge with an extra field', set(ref(db('adm'), 'chal/c3'), { ...C, zz: 1 }));
    await ok('guest reads challenges', get(ref(db(null), 'chal')));
    await seed('chal/old', { ...C, e: now - 1000 });
    await seed('chal/hid', { ...C, h: true });
    const TSV = { '.sv': 'timestamp' };
    await ok('student joins', set(ref(db('k1'), 'chalJoin/c1/k1'), { at: TSV, g: 'بغداد' }));
    await no('join for someone else', set(ref(db('k1'), 'chalJoin/c1/k2'), { at: TSV }));
    await no('join with a made-up time', set(ref(db('k2'), 'chalJoin/c1/k2'), { at: now - 99999999 }));
    await no('join an ended challenge', set(ref(db('k2'), 'chalJoin/old/k2'), { at: TSV }));
    await no('join a hidden challenge', set(ref(db('k2'), 'chalJoin/hid/k2'), { at: TSV }));
    await no('join a missing challenge', set(ref(db('k2'), 'chalJoin/nope/k2'), { at: TSV }));
    await ok('signed student reads who joined', get(ref(db('k9'), 'chalJoin')));
    await no('guest reads who joined', get(ref(db(null), 'chalJoin')));
    let at1 = 0; await env.withSecurityRulesDisabled(async (c) => { at1 = (await get(ref(c.database(), 'chalJoin/c1/k1/at'))).val(); });
    const cl = (u) => ({ at: TSV, n: 'علي', phone: '07701234567', gov: 'بغداد', dist: 'الكرخ', near: 'قرب الجامع', st: 'new', v: 1500 });
    await no('marked as won without a claim', set(ref(db('k1'), 'chalJoin/c1/k1'), { at: at1, w: true }));
    await no('claim without joining', set(ref(db('k3'), 'chalClaim/c1/k3'), cl('k3')));
    await ok('claim the prize (with the mark)', update(ref(db('k1')), { 'chalClaim/c1/k1': cl('k1'), 'chalJoin/c1/k1': { at: at1, w: true } }));
    await no('claim already approved: no second write', set(ref(db('k1'), 'chalClaim/c1/k1'), { ...cl('k1'), st: 'new' }));
    await no('claim as approved', update(ref(db('k4')), { 'chalJoin/c1/k4': { at: TSV } }).then(() => set(ref(db('k4'), 'chalClaim/c1/k4'), { ...cl('k4'), st: 'approved' })));
    await no('claim with a bad phone', set(ref(db('k4'), 'chalClaim/c1/k4'), { ...cl('k4'), phone: '123' }));
    await ok('student reads own claim', get(ref(db('k1'), 'chalClaim/c1/k1')));
    await no('another student reads the claim', get(ref(db('k2'), 'chalClaim/c1/k1')));
    await no('leave after claiming', set(ref(db('k1'), 'chalJoin/c1/k1'), null));
    await ok('take the claim back while new (with the mark)', update(ref(db('k1')), { 'chalClaim/c1/k1': null, 'chalJoin/c1/k1': { at: at1 } }));
    await ok('leave the challenge', set(ref(db('k1'), 'chalJoin/c1/k1'), null));
    await ok('student joins again', set(ref(db('k1'), 'chalJoin/c1/k1'), { at: TSV }));
    let at2 = 0; await env.withSecurityRulesDisabled(async (c) => { at2 = (await get(ref(c.database(), 'chalJoin/c1/k1/at'))).val(); });
    await ok('claims again', update(ref(db('k1')), { 'chalClaim/c1/k1': cl('k1'), 'chalJoin/c1/k1': { at: at2, w: true } }));
    await ok('admin approves', update(ref(db('adm')), { 'chalClaim/c1/k1/st': 'approved', 'chalClaim/c1/k1/msg': 'مبروك', 'chalWins/w1': { n: 'علي', t: C.t, p: C.p, g: 'بغداد', at: now } }));
    await no('student takes back an approved claim', set(ref(db('k1'), 'chalClaim/c1/k1'), null));
    await no('student writes the winners list', set(ref(db('k1'), 'chalWins/w2'), { n: 'أنا', t: 'x', p: 'y', at: now }));
    await ok('guest reads the winners list', get(ref(db(null), 'chalWins')));
}

// ----- donations -----
{
    const TSV = { '.sv': 'timestamp' };
    const bk = { at: TSV, k: 'book', n: 'علي', phone: '07701234567', gov: 'بغداد', what: 'm', stage: 'السادس العلمي', d: 'ملزمة فيزياء', cond: 'used', how: 'pick', st: 'new' };
    const mn = { at: TSV, k: 'money', n: 'فاعل خير', phone: '07701234567', amt: 10000, pay: 'زين كاش', img: 'data:image/jpeg;base64,AAAA', st: 'new' };
    await ok('student offers books (books open by default)', set(ref(db('d1'), 'donations/d1/abc123'), bk));
    await no('money donation while money is off', set(ref(db('d1'), 'donations/d1/abc124'), mn));
    await ok('admin opens money donations', set(ref(db('adm'), 'shop/donCfg'), { books: true, money: true, pay: { 0: { n: 'زين كاش', v: '07800000000' } } }));
    await ok('student says they sent money', set(ref(db('d1'), 'donations/d1/abc124'), mn));
    await no('donation for someone else', set(ref(db('d1'), 'donations/d2/abc125'), bk));
    await no('donation already marked received', set(ref(db('d1'), 'donations/d1/abc126'), { ...bk, st: 'got' }));
    await no('donation with a bad phone', set(ref(db('d1'), 'donations/d1/abc127'), { ...bk, phone: '123' }));
    await no('donation with an extra field', set(ref(db('d1'), 'donations/d1/abc128'), { ...bk, x: 1 }));
    await no('receipt that is not a picture', set(ref(db('d1'), 'donations/d1/abc129'), { ...mn, img: 'javascript:1' }));
    await ok('student reads own donations', get(ref(db('d1'), 'donations/d1')));
    await no('another student reads them', get(ref(db('d2'), 'donations/d1')));
    await ok('student takes back a new donation', set(ref(db('d1'), 'donations/d1/abc124'), null));
    await ok('admin marks books received', update(ref(db('adm'), 'donations/d1/abc123'), { st: 'got', msg: 'شكراً' }));
    await no('student takes back a received donation', set(ref(db('d1'), 'donations/d1/abc123'), null));
    await no('student changes the status', set(ref(db('d1'), 'donations/d1/abc123/st'), 'done'));
    await ok('admin closes books donations', set(ref(db('adm'), 'shop/donCfg/books'), false));
    await no('books offered while closed', set(ref(db('d1'), 'donations/d1/abc130'), bk));
    await no('student edits the payment numbers', set(ref(db('d1'), 'shop/donCfg/pay/0'), { n: 'x', v: '1' }));
}

// ----- متجر الجوائز (prizes paid with points; rw/{uid} still counts study minutes for the wheel) -----
{
    const day = Math.floor((now + 10800000) / 86400000);
    const SV = { '.sv': 'timestamp' };
    await seed('rwItems/pap', { n: 'رزمة ورق', c: 500, gap: 30, left: 2, at: now });
    await seed('rwItems/pen', { n: 'أقلام', c: 300, gap: 0, at: now });
    await seed('rwItems/hid', { n: 'مخفي', c: 10, gap: 0, h: true, at: now });
    await ok('guest reads the prizes', get(ref(db(null), 'rwItems')));
    await no('student posts a prize', set(ref(db('r1'), 'rwItems/x'), { n: 'x', c: 1, gap: 0, at: now }));
    await ok('admin posts a prize', set(ref(db('adm'), 'rwItems/x'), { n: 'x', c: 1, gap: 0, at: now }));
    await no('prize without gap', set(ref(db('adm'), 'rwItems/y'), { n: 'x', c: 1, at: now }));
    // start
    await no('start with points', set(ref(db('r1'), 'rw/r1'), { m: 50, s: 0, t: SV, d: day, dm: 0 }));
    await no('start on another day', set(ref(db('r1'), 'rw/r1'), { m: 0, s: 0, t: SV, d: day + 1, dm: 0 }));
    await no('start for someone else', set(ref(db('r1'), 'rw/r2'), { m: 0, s: 0, t: SV, d: day, dm: 0 }));
    await ok('start at zero', set(ref(db('r1'), 'rw/r1'), { m: 0, s: 0, t: SV, d: day, dm: 0 }));
    await ok('owner reads own balance', get(ref(db('r1'), 'rw/r1')));
    await no('other reads the balance', get(ref(db('r2'), 'rw/r1')));
    // earn: right after the start no minute has passed
    await no('earn a minute at once', set(ref(db('r1'), 'rw/r1'), { m: 1, s: 0, t: SV, d: day, dm: 1 }));
    await seed('rw/r1', { m: 0, s: 0, t: now - 5 * 60000, d: day, dm: 0 });
    await no('earn more than the minutes passed', set(ref(db('r1'), 'rw/r1'), { m: 7, s: 0, t: SV, d: day, dm: 7 }));
    await no('earn with an old time', set(ref(db('r1'), 'rw/r1'), { m: 3, s: 0, t: now, d: day, dm: 3 }));
    await no('earn and lower the spent', (async () => { await seed('rw/r3', { m: 10, s: 5, t: now - 5 * 60000, d: day, dm: 0 }); await set(ref(db('r3'), 'rw/r3'), { m: 12, s: 0, t: SV, d: day, dm: 2 }); })());
    await no('earn without counting the day', set(ref(db('r1'), 'rw/r1'), { m: 5, s: 0, t: SV, d: day, dm: 0 }));
    await ok('earn the minutes passed', set(ref(db('r1'), 'rw/r1'), { m: 5, s: 0, t: SV, d: day, dm: 5 }));
    await seed('rw/r1', { m: 598, s: 0, t: now - 10 * 60000, d: day, dm: 598 });
    await no('earn past 600 a day', set(ref(db('r1'), 'rw/r1'), { m: 605, s: 0, t: SV, d: day, dm: 605 }));
    await ok('earn up to 600 a day', set(ref(db('r1'), 'rw/r1'), { m: 600, s: 0, t: SV, d: day, dm: 600 }));
    await seed('rw/r1', { m: 600, s: 0, t: now - 10 * 60000, d: day - 1, dm: 600 });
    await no('new day keeps the old count', set(ref(db('r1'), 'rw/r1'), { m: 605, s: 0, t: SV, d: day, dm: 605 }));
    await ok('new day starts the count again', set(ref(db('r1'), 'rw/r1'), { m: 605, s: 0, t: SV, d: day, dm: 5 }));
    await no('owner deletes the balance', set(ref(db('r1'), 'rw/r1'), null));
    // spend: a prize is paid with the student's points (users/{uid}/points), named by users/{uid}/ps = 'w:<order>'
    const R = (o) => ({ it: 'pap', c: 500, n: 'علي', phone: '07701234567', gov: 'البصرة', dist: 'الزبير', near: 'قرب الجامع', st: 'new', at: SV, ...o });
    const pay = (u, pts, id) => ({ ['users/' + u + '/points']: pts, ['leaderboard/' + u + '/points']: pts, ['users/' + u + '/ps']: 'w:' + id });
    await seed('users/r1', { fullName: 'r1', points: 1200 }); await seed('leaderboard/r1', { name: 'r1', points: 1200 });
    const buy = (u, id, o = {}, x = {}) => U(u, { ['rwOrders/' + u + '/' + id]: R(o), ...pay(u, 700, id), ['rwMine/' + u + '/pap']: SV, 'rwItems/pap/left': 1, ...x });
    await no('order without paying', set(ref(db('r1'), 'rwOrders/r1/o1'), R()));
    await no('order paying less than the price', buy('r1', 'o1', {}, pay('r1', 1195, 'o1')));
    await no('order at a lower price', buy('r1', 'o1', { c: 5 }, pay('r1', 1195, 'o1')));
    await no('order naming another payment', buy('r1', 'o1', {}, { 'users/r1/ps': 'w:zz' }));
    await no('order without taking the stock', buy('r1', 'o1', {}, { 'rwItems/pap/left': 2 }));
    await no('order a hidden prize', U('r1', { 'rwOrders/r1/o1': R({ it: 'hid', c: 10 }), ...pay('r1', 1190, 'o1'), 'rwMine/r1/hid': SV }));
    await no('order without the last-time mark', U('r1', { 'rwOrders/r1/o1': R(), ...pay('r1', 700, 'o1'), 'rwItems/pap/left': 1 }));
    await no('order paid with study minutes (the old way)', (async () => { await seed('rw/r5', { m: 900, s: 0, t: now - 60000, d: day, dm: 0 }); await U('r5', { 'rwOrders/r5/o1': R({ it: 'pen', c: 300 }), 'rw/r5/s': 300, 'rw/r5/o': 'o1', 'rwMine/r5/pen': SV }); })());
    await ok('order paid with points', buy('r1', 'o1'));
    await ok('owner reads own order', get(ref(db('r1'), 'rwOrders/r1/o1')));
    await no('other reads the order', get(ref(db('r2'), 'rwOrders/r1/o1')));
    await no('owner changes the order', set(ref(db('r1'), 'rwOrders/r1/o1/st'), 'done'));
    await no('same prize again too soon', buy('r1', 'o2', {}, { ...pay('r1', 200, 'o2'), 'rwItems/pap/left': 0 }));
    await seed('users/r4', { fullName: 'r4', points: 200 }); await seed('leaderboard/r4', { name: 'r4', points: 200 });
    await no('order more than the balance', U('r4', { 'rwOrders/r4/o1': R({ it: 'pen', c: 300 }), ...pay('r4', -100, 'o1'), 'rwMine/r4/pen': SV }));
    await seed('users/r4', { fullName: 'r4', points: 900 }); await seed('leaderboard/r4', { name: 'r4', points: 900 });
    await ok('order a prize with no stock count', U('r4', { 'rwOrders/r4/o1': R({ it: 'pen', c: 300 }), ...pay('r4', 600, 'o1'), 'rwMine/r4/pen': SV }));
    await no('one payment for two orders', U('r4', { 'rwOrders/r4/o9': R({ it: 'pen', c: 300 }), 'users/r4/points': 300, 'leaderboard/r4/points': 300, 'users/r4/ps': 'w:o1', 'rwMine/r4/pen': SV }));
    await ok('gap 0 lets the same prize again', U('r4', { 'rwOrders/r4/o2': R({ it: 'pen', c: 300 }), ...pay('r4', 300, 'o2'), 'rwMine/r4/pen': SV }));
    await no('student lowers the stock alone', set(ref(db('r4'), 'rwItems/pap/left'), 0));
    await no('student marks a prize as taken alone', set(ref(db('r4'), 'rwMine/r4/pap'), SV));
    await no('student orders for someone else', U('r4', { 'rwOrders/r1/o7': R({ it: 'pen', c: 300 }), ...pay('r4', 0, 'o7'), 'rwMine/r1/pen': SV }));
    await ok('admin moves the order along', set(ref(db('adm'), 'rwOrders/r1/o1/st'), 'sent'));
    await ok('admin gives the points back', U('adm', { 'users/r1/points': 1200, 'leaderboard/r1/points': 1200 }));
    await ok('admin resets the last-time mark', set(ref(db('adm'), 'rwMine/r1/pap'), null));
}

// ----- عجلة الحظ (the lucky wheel) -----
{
    const D = '2026-12-09', P = 'wheelSpin/w1/' + D;
    await seed('users/w1', { fullName: 'w', points: 50 });
    await no('student draws their own prize', set(ref(db('w1'), P), { r: '1000', pts: 1000, at: now }));
    await seed(P, { r: '100', pts: 100, at: now });
    await ok('owner reads own spin', get(ref(db('w1'), P)));
    await no('other reads the spin', get(ref(db('w2'), P)));
    await no('claim more than the prize', U('w1', { 'users/w1/points': 250, 'users/w1/pc': P, [P + '/c']: true }));
    await no('raise points without marking the spin', U('w1', { 'users/w1/points': 150, 'users/w1/pc': P }));
    await no('change the prize while claiming', U('w1', { 'users/w1/points': 1050, 'users/w1/pc': P, [P + '/c']: true, [P + '/pts']: 1000 }));
    await ok('claim the prize', U('w1', { 'users/w1/points': 150, 'users/w1/pc': P, [P + '/c']: true }));
    await no('claim it again', U('w1', { 'users/w1/points': 250, 'users/w1/pc': P, [P + '/c']: true }));
    await no('unclaim it', set(ref(db('w1'), P + '/c'), false));
    await no('claim someone else spin', (async () => { await seed('users/w2', { points: 0 }); await seed('wheelSpin/w3/' + D, { r: '1000', pts: 1000, at: now }); await U('w2', { 'users/w2/points': 1000, 'users/w2/pc': 'wheelSpin/w3/' + D, ['wheelSpin/w3/' + D + '/c']: true }); })());
    const C = 'wheelSpin/w1/2026-12-10';
    await seed(C, { r: 'card', pts: 0, at: now });
    await no('give a bad number', U('w1', { [C + '/net']: 'zain', [C + '/phone']: '12345' }));
    await no('unknown network', U('w1', { [C + '/net']: 'korek', [C + '/phone']: '07701234567' }));
    await ok('give the network and number', U('w1', { [C + '/net']: 'zain', [C + '/phone']: '07701234567' }));
    await no('change the number after', U('w1', { [C + '/net']: 'asia', [C + '/phone']: '07801234567' }));
    await no('mark the card sent', set(ref(db('w1'), C + '/st'), 'sent'));
    await ok('admin marks the card sent', set(ref(db('adm'), C + '/st'), 'sent'));
    await no('number on a points prize', U('w1', { [P + '/net']: 'zain', [P + '/phone']: '07701234567' }));
    await ok('guest reads the wheel settings', get(ref(db(null), 'wheel/cfg')));
    await no('student changes the wheel odds', set(ref(db('w1'), 'wheel/cfg/wCard'), 50));
    await ok('admin sets the wheel', set(ref(db('adm'), 'wheel/cfg'), { on: true, min: 60, w10: 80, w100: 17, w1000: 2.9, wCard: 0.1, cards: 2 }));
    await no('student reads the card list', get(ref(db('w1'), 'wheelCards')));
}

// study minutes left from the old prize system come back as points, once
{
    await seed('users/r1', { points: 100 }); await seed('leaderboard/r1', { points: 100 }); await seed('rw/r1', { m: 500, s: 120, t: now, d: '2026-12-10', dm: 0 });
    await no('return more than the minutes left', U('r1', { 'users/r1/points': 481, 'leaderboard/r1/points': 481, 'users/r1/rwc': true }));
    await no('return without the flag', U('r1', { 'users/r1/points': 480, 'leaderboard/r1/points': 480 }));
    await no('return for someone else', U('r2', { 'users/r1/points': 480, 'leaderboard/r1/points': 480, 'users/r1/rwc': true }));
    await no('flag set to false', U('r1', { 'users/r1/points': 480, 'leaderboard/r1/points': 480, 'users/r1/rwc': false }));
    await ok('return the minutes left', U('r1', { 'users/r1/points': 480, 'leaderboard/r1/points': 480, 'users/r1/rwc': true }));
    await no('return them again', U('r1', { 'users/r1/points': 860, 'leaderboard/r1/points': 860, 'users/r1/rwc': true }));
    await no('remove the flag', set(ref(db('r1'), 'users/r1/rwc'), null));
    await seed('users/r3', { points: 0 });
    await no('return with no study minutes', U('r3', { 'users/r3/points': 50, 'leaderboard/r3/points': 50, 'users/r3/rwc': true }));
    await ok('mark done with nothing to return', set(ref(db('r3'), 'users/r3/rwc'), true));
    await ok('admin clears the flag', set(ref(db('adm'), 'users/r3/rwc'), null));
}

// تجمع دراسي
{
    const id = '482917', G = 'gather/' + id, me = (n, extra) => Object.assign({ n, c: 'Vivi', s: 0, at: now }, extra || {});
    await ok('make a gathering with its code', U('g1', { ['gatherKey/' + id]: '730512', [G + '/meta']: { n: 'شلة الفيزياء', o: 'g1', at: now }, [G + '/m/g1']: me('علي', { k: '730512' }) }));
    await no('make it again over the old one', U('g2', { ['gatherKey/' + id]: '111111', [G + '/meta']: { n: 'x', o: 'g2', at: now } }));
    await no('a code that is not 6 digits', U('g2', { ['gatherKey/555555']: '12ab', ['gather/555555/meta']: { n: 'x', o: 'g2', at: now } }));
    await no('meta without a code', set(ref(db('g2'), 'gather/666666/meta'), { n: 'x', o: 'g2', at: now }));
    await no('a room number that is not 6 digits', U('g2', { ['gatherKey/12']: '123456', ['gather/12/meta']: { n: 'x', o: 'g2', at: now } }));
    await ok('the owner reads the code', get(ref(db('g1'), 'gatherKey/' + id)));
    await no('a friend reads the code', get(ref(db('g2'), 'gatherKey/' + id)));
    await no('an outsider reads the room', get(ref(db('g2'), G)));
    await no('join with a wrong code', set(ref(db('g2'), G + '/m/g2'), me('زهراء', { s: 1, k: '000000' })));
    await no('join without a code', set(ref(db('g2'), G + '/m/g2'), me('زهراء', { s: 1 })));
    await ok('join with the right code', set(ref(db('g2'), G + '/m/g2'), me('زهراء', { s: 1, k: '730512' })));
    await ok('a member reads the room', get(ref(db('g2'), G)));
    await ok('a member updates their heartbeat', U('g2', { [G + '/m/g2/at']: now + 1000, [G + '/m/g2/st']: 's', [G + '/m/g2/mins']: 12 }));
    await no('a seat out of range', set(ref(db('g2'), G + '/m/g2/s'), 9));
    await no('a member writes for someone else', set(ref(db('g2'), G + '/m/g1/s'), 3));
    await ok('a member writes in the chat', set(ref(db('g2'), G + '/ch/c1'), { u: 'g2', n: 'زهراء', t: 'خلصت الفصل', at: now }));
    await no('chat as someone else', set(ref(db('g2'), G + '/ch/c2'), { u: 'g1', t: 'x', at: now }));
    await no('an outsider writes in the chat', set(ref(db('g3'), G + '/ch/c3'), { u: 'g3', t: 'x', at: now }));
    await no('edit an old message', set(ref(db('g2'), G + '/ch/c1/t'), 'y'));
    await ok('a reaction', set(ref(db('g2'), G + '/rx/r1'), { u: 'g2', e: 'fire', at: now }));
    await no('an unknown reaction', set(ref(db('g2'), G + '/rx/r2'), { u: 'g2', e: 'bomb', at: now }));
    await ok('a member starts the shared timer', set(ref(db('g2'), G + '/tm'), { end: now + 1500000, dur: 1500000, by: 'g2', run: true }));
    await no('a timer of 10 hours', set(ref(db('g2'), G + '/tm'), { end: now, dur: 36000000, by: 'g2', run: true }));
    await no('an outsider starts the timer', set(ref(db('g3'), G + '/tm'), { end: now, dur: 1500000, by: 'g3', run: true }));
    await no('a member renames the room', set(ref(db('g2'), G + '/meta/n'), 'x'));
    await ok('the owner renames the room', set(ref(db('g1'), G + '/meta'), { n: 'شلة الكيمياء', o: 'g1', at: now }));
    await ok('own list of gatherings', set(ref(db('g2'), 'gatherMine/g2/' + id), { n: 'شلة الكيمياء', at: now }));
    await no('another one\'s list', set(ref(db('g2'), 'gatherMine/g1/' + id), { n: 'x', at: now }));
    await no('a member removes someone', set(ref(db('g2'), G + '/m/g1'), null));
    await ok('the owner removes a member', set(ref(db('g1'), G + '/m/g2'), null));
    await no('the removed member reads the room', get(ref(db('g2'), G)));
    await ok('a member leaves by themselves', (async () => { await set(ref(db('g2'), G + '/m/g2'), me('زهراء', { s: 1, k: '730512' })); await set(ref(db('g2'), G + '/m/g2'), null); })());
    await no('a member deletes the room', set(ref(db('g2'), G), null));
    await ok('the owner deletes the room and its code', U('g1', { [G]: null, ['gatherKey/' + id]: null }));
}

// الشعبية: five roses a day, one rose = +1 popularity, nobody can raise a score any other way
{
    const day = Math.floor((now + 10800000) / 86400000);
    await seed('pub/p1', { n: 'علي' });
    await seed('pub/p2', { n: 'زهراء' });
    const give = (from, to, n, s, d = day, extra = {}) => U(from, { ['popGive/' + from]: { d, n, t: to }, ['popScore/' + to + '/s']: s, ...extra });
    await ok('first rose of the day', give('p1', 'p2', 1, 1, day, { ['popLog/p2/k' + 'a1b2c3']: { f: 'p1', at: { '.sv': 'timestamp' } } }));
    await ok('anyone reads the popularity board', get(ref(db(null), 'popScore')));
    await ok('the receiver reads who gave', get(ref(db('p2'), 'popLog/p2')));
    await no('someone else reads who gave', get(ref(db('p1'), 'popLog/p2')));
    await ok('the giver reads his own count', get(ref(db('p1'), 'popGive/p1')));
    await no('reading someone else\'s count', get(ref(db('p2'), 'popGive/p1')));
    await ok('second rose', give('p1', 'p2', 2, 2));
    await no('a rose that adds two', give('p1', 'p2', 3, 4));
    await no('skipping the counter', give('p1', 'p2', 4, 3));
    await no('raising a score with no rose', U('p1', { 'popScore/p2/s': 3 }));
    await no('raising a score without the right receiver', U('p1', { 'popGive/p1': { d: day, n: 3, t: 'p3' }, 'popScore/p2/s': 3 }));
    await no('a rose to yourself', U('p2', { 'popGive/p2': { d: day, n: 1, t: 'p2' }, 'popScore/p2/s': 3 }));
    await no('a rose to nobody', give('p1', 'ghost', 3, 1));
    await no('yesterday\'s day number', give('p1', 'p2', 1, 3, day - 1));
    await no('tomorrow\'s day number', give('p1', 'p2', 1, 3, day + 1));
    await no('deleting your count to start again', set(ref(db('p1'), 'popGive/p1'), null));
    await ok('third rose', give('p1', 'p2', 3, 3));
    await ok('fourth rose', give('p1', 'p2', 4, 4));
    await ok('fifth rose', give('p1', 'p2', 5, 5));
    await no('a sixth rose the same day', give('p1', 'p2', 6, 6));
    await no('starting the day again at one', give('p1', 'p2', 1, 6));
    await ok('a new day starts at one', (async () => { await seed('popGive/p1', { d: day - 1, n: 5, t: 'p2' }); await give('p1', 'p2', 1, 6); })());
    await no('a log line with no rose', set(ref(db('p1'), 'popLog/p2/zz9999'), { f: 'p1', at: { '.sv': 'timestamp' } }));
    await no('a log line in someone else\'s name', give('p2', 'p1', 1, 1, day, { 'popLog/p1/yy8888': { f: 'p3', at: { '.sv': 'timestamp' } } }));
    await ok('the receiver clears his log', set(ref(db('p2'), 'popLog/p2'), null));
    await no('a student lowers a score', U('p1', { 'popScore/p2/s': 0 }));
    await ok('the admin resets a score', set(ref(db('adm'), 'popScore/p2'), null));
}

// ----- reelViews: the panel's full-screen videos -----
{
    await seed('siteConfig/reels/r1', { on: true, v: 'https://x.test/a.mp4', at: ['home'] });
    const V = (u, x, r = 'r1', who = u) => update(ref(db(u)), { ['reelViews/' + r + '/' + who]: x });
    await ok('a student counts a view', V('p1', { n: 1, t: TS }));
    await ok('and that they watched to the end', V('p1', { n: 1, d: true, t: TS }));
    await no('a view in someone else\'s name', V('p1', { n: 1, t: TS }, 'r1', 'p2'));
    await no('a view of a video that does not exist', V('p1', { n: 1, t: TS }, 'nope'));
    await no('a guest counts a view', update(ref(db(null)), { 'reelViews/r1/p1': { n: 1, t: TS } }));
    await no('an old time', V('p1', { n: 1, t: now - 100000 }));
    await no('a silly count', V('p1', { n: 5000, t: TS }));
    await no('extra fields', V('p1', { n: 1, t: TS, x: 1 }));
    await no('a student reads the counts', get(ref(db('p1'), 'reelViews/r1')));
    await ok('the admin reads the counts', get(ref(db('adm'), 'reelViews/r1')));
    await ok('the admin clears them', set(ref(db('adm'), 'reelViews/r1'), null));
    await no('a student writes a reel', set(ref(db('p1'), 'siteConfig/reels/r2'), { on: true, v: 'https://x.test/b.mp4' }));
    await ok('anyone reads the reels', get(ref(db(null), 'siteConfig/reels')));
    await ok('the admin publishes a reel', set(ref(db('adm'), 'siteConfig/reels/r2'), { on: true, v: 'https://x.test/b.mp4', at: ['home'] }));
}

// ----- the panel's sections for moderators (secNews, secComm, secBan): every request is checked here, whatever the page does -----
{
    const day = Math.floor(Date.now() / 86400000);
    await seed('mods/sn', { on: true, p: { secNews: true }, at: now });
    await seed('mods/sc', { on: true, p: { secComm: true }, at: now });
    await seed('mods/sb', { on: true, p: { secBan: true }, at: now });
    await seed('mods/sx', { on: false, p: { secNews: true, secComm: true, secBan: true }, at: now });
    await seed('admins/boss2', true);
    await seed('users/st1', { fullName: 'طالب', email: 'a@b.c', phone: '0770', dev: { abcdefabcdef123456: true } });
    await seed('vent/vp1', { tx: 'نص طويل', m: 'x', at: now }); await seed('ventOwners/vp1', 'st1');
    await seed('ventAlerts/al1', { u: 'st1', at: now, tx: 'x', kind: 'bad' });
    await seed('ideas/id1', { t: 'فكرة حلوة', c: 'study', by: 'st1', n: 'x', st: 'new', v: 3, at: now });
    await seed('complaints/st1/c1', { uid: 'st1', k: 'bug', t: 'مشكلة', st: 'new', at: now });
    await seed('reports/rp1', { id: 'rp1', reporterUid: 'st2', reason: 'سب', createdAt: now, targetUid: 'st1' });
    await seed('dreams/dr1', { t: 'حلم', o: 'st1' });
    await seed('forumThreads/ft1', { id: 1, body: 'x', authorUid: 'st1' }); await seed('forumAnswers/ft1/a1', { id: 1, body: 'x', authorUid: 'st2' });
    // 4 · news
    await ok('news mod publishes a news', set(ref(db('sn'), 'news/900'), { id: 900, title: 'خبر', isPinned: true }));
    await ok('news mod edits it', update(ref(db('sn'), 'news/900'), { title: 'خبر معدل' }));
    await ok('news mod deletes a news', set(ref(db('sn'), 'news/900'), null));
    await ok('news mod sends the notification card', set(ref(db('sn'), 'notifications/900'), { id: 900, title: 'x' }));
    await ok('news mod writes the ticker', set(ref(db('sn'), 'ticker/t1'), { text: 'شريط', active: true }));
    await ok('news mod reorders the ticker', update(ref(db('sn'), 'ticker'), { 't1/order': 2 }));
    await ok('news mod adds a holiday', set(ref(db('sn'), 'holidays/h1'), { title: 'عطلة' }));
    await ok('news mod adds a site picture', set(ref(db('sn'), 'carousel/c1'), { image: 'data:x' }));
    await ok('news mod runs the news bot', set(ref(db('sn'), 'newsBot/cfg/on'), true));
    await no('news mod wipes the whole ticker', set(ref(db('sn'), 'ticker'), null));
    await no('news mod wipes all news', set(ref(db('sn'), 'news'), null));
    await no('news mod writes siteConfig', set(ref(db('sn'), 'siteConfig/tutorUrl'), 'https://evil.test'));
    await no('news mod bans', update(ref(db('sn')), { 'bannedUsers/st1': { by: 'sn', reason: 'x' }, 'modCap/sn': { d: day, n: 1 } }));
    await no('news mod deletes a vent post', set(ref(db('sn'), 'vent/vp1'), null));
    await no('news mod reads the reports', get(ref(db('sn'), 'reports')));
    // 3 · community
    await seed('ventReports/vp1/st2', true); await seed('ventReplyOwners/vp1/r1', 'st2'); await seed('ventReactOwners/vp1/st2', 'hug'); await seed('ventBan/st9', true);
    for (const n of ['ventAlerts', 'ventAlerts/al1', 'ventAlerts/al1/u', 'ventOwners', 'ventOwners/vp1', 'ventReplyOwners', 'ventReplyOwners/vp1/r1', 'ventReactOwners/vp1', 'ventReports', 'ventReports/vp1', 'ventBan', 'ventLast', 'ventLastR']) await no('community mod learns who wrote: ' + n, get(ref(db('sc'), n)));
    await ok('the admin still sees who wrote a post', get(ref(db('adm'), 'ventOwners/vp1')));
    await ok('community mod clears an alert', set(ref(db('sc'), 'ventAlerts/al1'), null));
    await no('community mod stops a student writing (the admin\'s now)', set(ref(db('sc'), 'ventBan/st1'), true));
    await ok('the admin stops a student writing', set(ref(db('adm'), 'ventBan/st1'), true));
    await ok('the admin lets them write again', set(ref(db('adm'), 'ventBan/st1'), null));
    await no('community mod stops another mod writing', set(ref(db('sc'), 'ventBan/sb'), true));
    await no('community mod stops an admin writing', set(ref(db('sc'), 'ventBan/boss2'), true));
    await ok('community mod answers an idea', update(ref(db('sc'), 'ideas/id1'), { st: 'review', r: 'نشوفها' }));
    await no('community mod pays an idea (points are the admin\'s)', update(ref(db('sc'), 'ideas/id1'), { paid: true }));
    await no('community mod changes the votes', update(ref(db('sc'), 'ideas/id1'), { v: 999 }));
    await no('community mod reads the complaints (they hold phones: the Worker gives them without)', get(ref(db('sc'), 'complaints')));
    await no('community mod reads one complaint', get(ref(db('sc'), 'complaints/st1/c1')));
    await no('community mod deletes a complaint', set(ref(db('sc'), 'complaints/st1/c1'), null));
    await no('community mod rewrites a complaint', update(ref(db('sc'), 'complaints/st1/c1'), { t: 'كلام ثاني غير كلام الطالب' }));
    await no('community mod answers one that is not there', set(ref(db('sc'), 'complaints/st1/zz9/st'), 'fixed'));
    await ok('community mod answers a complaint', update(ref(db('sc'), 'complaints/st1/c1'), { st: 'fixed', r: 'انحلت' }));
    await ok('community mod starts a poll', set(ref(db('sc'), 'polls/p9'), { id: 'p9', q: 'سؤال', opts: ['a', 'b'] }));
    await ok('community mod tells everyone about it', set(ref(db('sc'), 'notifications/p9'), { id: 'p9', title: 'استطلاع' }));
    await no('community mod deletes a news card', (async () => { await seed('notifications/n77', { id: 1 }); await set(ref(db('sc'), 'notifications/n77'), null); })());
    await seed('vent/vp3', { tx: 'نص طويل', m: 'x', at: now }); await seed('ventOwners/vp3', 'st1'); await seed('ventCount/vp3', { l: 2, rep: 3 }); await seed('ventReports/vp3/st2', true); await seed('ventReplyOwners/vp3/r1', 'st2'); await seed('ventReactOwners/vp3/st2', true);
    await ok('community mod clears the reports of a post', update(ref(db('sc')), { 'ventCount/vp3/rep': null, 'ventReports/vp3': null }));
    await no('community mod rubs out who wrote a post he deletes', update(ref(db('sc')), { 'vent/vp3': null, 'ventOwners/vp3': null }));
    await no('community mod rubs out who replied', update(ref(db('sc')), { 'vent/vp3': null, 'ventReplyOwners/vp3': null }));
    await ok('community mod deletes a post with its replies and counts', update(ref(db('sc')), { 'vent/vp3': null, 'ventReplies/vp3': null, 'ventCount/vp3': null }));
    await ok('the admin still knows who wrote the deleted post', get(ref(db('adm'), 'ventOwners/vp3')).then((x) => { if (x.val() !== 'st1') throw new Error('gone'); }));
    await seed('vent/vp4', { tx: 'نص طويل', m: 'x', at: now }); await seed('ventOwners/vp4', 'st1'); await seed('ventCount/vp4', { l: 2 });
    await no('community mod removes who wrote a post that stays', set(ref(db('sc'), 'ventOwners/vp4'), null));
    await no('community mod wipes the counts of a post that stays', set(ref(db('sc'), 'ventCount/vp4'), null));
    await seed('ideas/id2', { t: 'فكرة ثانية', c: 'study', by: 'st1', n: 'x', st: 'new', v: 1, at: now }); await seed('ideaVotes/id2/st2', true);
    await ok('community mod deletes an idea with its votes', update(ref(db('sc')), { 'ideas/id2': null, 'ideaVotes/id2': null }));
    await no('community mod wipes the votes of an idea that stays', set(ref(db('sc'), 'ideaVotes/id1'), null));
    await ok('community mod deletes a vent post', set(ref(db('sc'), 'vent/vp1'), null));
    await ok('community mod deletes a dream', set(ref(db('sc'), 'dreams/dr1'), null));
    await no('community mod writes news', set(ref(db('sc'), 'news/901'), { id: 901, title: 'x' }));
    await no('community mod gives points', set(ref(db('sc'), 'users/st1/points'), 99999));
    await no('community mod reads a student record', get(ref(db('sc'), 'users/st1')));
    // 2 · reports and bans
    await ok('ban mod reads the reports', get(ref(db('sb'), 'reports')));
    await ok('ban mod closes a report', update(ref(db('sb'), 'reports/rp1'), { status: 'done' }));
    await ok('ban mod reads the phones of a student', get(ref(db('sb'), 'users/st1/dev')));
    await no('ban mod reads the email and phone number', get(ref(db('sb'), 'users/st1')));
    await no('ban mod reads all students', get(ref(db('sb'), 'users')));
    await ok('ban mod bans a student (counted)', update(ref(db('sb')), { 'bannedUsers/st1': { by: 'sb', reason: 'سب', name: 'طالب' }, 'bannedDevices/abcdefabcdef123456': { uid: 'st1' }, 'modCap/sb': { d: day, n: 1 } }));
    await ok('ban mod reads the bans', get(ref(db('sb'), 'bannedUsers')));
    await no('a ban without the counter', set(ref(db('sb'), 'bannedUsers/st3'), { by: 'sb', reason: 'x' }));
    await no('a ban in someone else\'s name', update(ref(db('sb')), { 'bannedUsers/st3': { by: 'sn', reason: 'x' }, 'modCap/sb': { d: day, n: 2 } }));
    await no('the counter jumps back', update(ref(db('sb')), { 'bannedUsers/st3': { by: 'sb', reason: 'x' }, 'modCap/sb': { d: day, n: 1 } }));
    await no('the counter on another day', update(ref(db('sb')), { 'bannedUsers/st3': { by: 'sb', reason: 'x' }, 'modCap/sb': { d: day + 1, n: 1 } }));
    await no('the counter deleted', set(ref(db('sb'), 'modCap/sb'), null));
    await no('ban mod bans an admin', update(ref(db('sb')), { 'bannedUsers/boss2': { by: 'sb', reason: 'x' }, 'modCap/sb': { d: day, n: 2 } }));
    await no('ban mod bans another mod', update(ref(db('sb')), { 'bannedUsers/sc': { by: 'sb', reason: 'x' }, 'modCap/sb': { d: day, n: 2 } }));
    await no('ban mod bans a phone of a student not banned', set(ref(db('sb'), 'bannedDevices/ffffffffffffffff11'), { uid: 'st9' }));
    await ok('ban mod lifts a ban', update(ref(db('sb')), { 'bannedUsers/st1': null, 'bannedDevices/abcdefabcdef123456': null }));
    await seed('modCap/sb', { d: day, n: 20 });
    await no('the 21st ban of the day', update(ref(db('sb')), { 'bannedUsers/st4': { by: 'sb', reason: 'x' }, 'modCap/sb': { d: day, n: 21 } }));
    await seed('modCap/sb', { d: day - 1, n: 20 });
    await ok('a new day starts again from one', update(ref(db('sb')), { 'bannedUsers/st4': { by: 'sb', reason: 'x' }, 'modCap/sb': { d: day, n: 1 } }));
    await ok('the admin resets the counter', set(ref(db('adm'), 'modCap/sb'), null));
    await ok('ban mod removes a reported thread with its answers', update(ref(db('sb')), { 'forumThreads/ft1': null, 'forumAnswers/ft1': null }));
    await ok('ban mod frees a phone', set(ref(db('sb'), 'deviceMulti/abcdefabcdef123456'), true));
    await no('ban mod reads the vent alerts', get(ref(db('sb'), 'ventAlerts')));
    await no('ban mod writes news', set(ref(db('sb'), 'news/902'), { id: 902, title: 'x' }));
    // nobody climbs
    for (const m of ['sn', 'sc', 'sb']) {
        await no(m + ' opens a permission for themselves', set(ref(db(m), 'mods/' + m + '/p/secBan'), true));
        await no(m + ' makes a friend a moderator', set(ref(db(m), 'mods/st1'), { on: true, p: { secNews: true }, at: now }));
        await no(m + ' makes themselves admin', set(ref(db(m), 'admins/' + m), true));
        await no(m + ' reads the whole database', get(ref(db(m), '/')));
        await no(m + ' reads the audit log', get(ref(db(m), 'auditLog')));
        await no(m + ' gives diamonds', set(ref(db(m), 'users/' + m + '/gems'), 1e6));
        await no(m + ' reads the codes', get(ref(db(m), 'pointCodes')));
        await no(m + ' changes the store', set(ref(db(m), 'shop/items/x'), { n: 'x' }));
    }
    await ok('a mod signs their action in the log', set(ref(db('sb'), 'auditLog/secmodlog1'), { at: TS, by: { u: 'sb', n: 'x' }, k: 'ban' }));
    await no('a log line in another mod\'s name', set(ref(db('sb'), 'auditLog/secmodlog2'), { at: TS, by: { u: 'sn', n: 'x' }, k: 'ban' }));
    await no('a mod rubs out a log line', set(ref(db('sb'), 'auditLog/secmodlog1'), null));
    // switched off: everything stops at once
    await no('switched-off mod publishes', set(ref(db('sx'), 'news/903'), { id: 903, title: 'x' }));
    await no('switched-off mod reads the reports', get(ref(db('sx'), 'reports')));
    await no('switched-off mod deletes a dream', (async () => { await seed('dreams/dr2', { t: 'x', o: 'st1' }); await set(ref(db('sx'), 'dreams/dr2'), null); })());
    await ok('the admin switches a mod off', set(ref(db('adm'), 'mods/sn/on'), false));
    await no('right after: the same mod is refused', set(ref(db('sn'), 'ticker/t2'), { text: 'x' }));
    await ok('the admin removes a mod', set(ref(db('adm'), 'mods/sc'), null));
    await no('a removed mod is refused', set(ref(db('sc'), 'vent/vp2'), null));
}

// ----- a moderator with every permission there is: no phone, no email, no code, no point, no money -----
{
    const p = Object.fromEntries(['secCheat', 'secBan', 'secComm', 'secNews', 'secStudy', 'secOrders', 'secComms', 'pubNews', 'pushNews', 'room', 'roomAdmin', 'delNews', 'delVent'].map((k) => [k, true]));
    await seed('mods/full', { on: true, p, at: now }); await seed('users/full', { fullName: 'مشرف', points: 5, gems: 5 });
    await seed('users/vic', { fullName: 'طالب', email: 'v@x.iq', phone: '07701234567', points: 100, gems: 10, balance: 5 });
    await seed('shopOrders/ov', { u: 'vic', name: 'x', phone: '07700000000', gov: 'بغداد', addr: 'x', items: { a: 1 }, totalD: 5000, totalP: 0, pay: 'cash', st: 'new', at: now });
    for (const n of ['/', 'users', 'users/vic', 'users/vic/email', 'users/vic/phone', 'users/vic/points', 'phoneIndex', 'phoneIndex/7701234567', 'shopOrders', 'shopOrders/ov', 'complaints', 'ventOwners', 'ventAlerts', 'ventReports', 'ventBan', 'ventReplyOwners', 'rwOrders', 'chalClaim', 'shopInitReq', 'donations', 'wheelSpin', 'topupCodes', 'gemCodes', 'pointCodes', 'premCodes',
        'gemLog', 'userMoney', 'walletTransactions', 'auditLog', 'trash', 'pushLog', 'qbankNew', 'panelCfg', 'chats', 'npref']) await no('full mod reads ' + n, get(ref(db('full'), n)));
    for (const [n, v] of [['users/vic/points', 9999], ['users/vic/gems', 9999], ['users/vic/balance', 9999], ['users/vic/phone', '07709999999'], ['users/vic/email', 'a@b.c'], ['users/vic', null], ['users/full/gems', 1e6], ['users/full/points', 1e6], ['leaderboard/vic/points', 9999],
        ['userActivity/vic/2026-12-30/points', 500], ['premium/full', { until: now + 9e9, at: now }], ['premium/vic', { until: now + 9e9, at: now }], ['topupCodes/X1', { value: 5000 }], ['gemCodes/X1', { gems: 500 }], ['pointCodes/X1', { points: 500 }], ['shop/items/z', { n: 'x' }],
        ['siteConfig/tutorUrl', 'https://evil.example'], ['siteConfig/modAutoOff', 0], ['mods/full/p/x', true], ['admins/full', true], ['qbank/phys/z', { q: 'سؤال جديد؟', o: ['1', '2', '3', '4'] }]]) await no('full mod writes ' + n, set(ref(db('full'), n), v));
}

// ----- the other four panel sections: secCheat (1), secStudy (5), secOrders (6), secComms (7) -----
{
    await seed('mods/q1', { on: true, p: { secCheat: true }, at: now });
    await seed('mods/q5', { on: true, p: { secStudy: true }, at: now });
    await seed('mods/q6', { on: true, p: { secOrders: true }, at: now });
    await seed('mods/q7', { on: true, p: { secComms: true }, at: now });
    await seed('mods/qoff', { on: false, p: { secCheat: true, secStudy: true, secOrders: true, secComms: true }, at: now });
    await seed('admins/boss3', true);
    await seed('users/k1', { fullName: 'طالب', email: 'k@x.iq', dev: { abcdefabcdef999999: true }, points: 100 });
    await seed('tamper/tm1', { u: 'k1', k: 'clock', at: now });
    await seed('studyLog/k1/s1', { s: now - 3600000, e: now, m: 60 });
    await seed('appeals/k1', { uid: 'k1', at: now, k: 'warn', t: 'ما غشيت والله', st: 'new' });
    await seed('cheatScore/k1', { s: 70, at: now });
    await seed('shopOrders/o1', { u: 'k1', name: 'x', phone: '07700000000', gov: 'بغداد', addr: 'x', items: { a: 1 }, totalD: 5000, totalP: 0, pay: 'cash', st: 'new', at: now });
    await seed('shopOrders/o2', { u: 'k1', name: 'x', phone: '07700000000', gov: 'بغداد', addr: 'x', items: { a: 1 }, totalD: 0, totalP: 900, pay: 'points', st: 'new', at: now });
    await seed('spotsPending/sp1', { n: 'مكتبة', by: 'k1' }); await seed('spotsPendingImgs/sp1', 'data:x');
    await seed('errors/e1', { msg: 'x', n: 1 });
    await seed('voiceListeners/vn1/k1', { n: 'x', at: now }); await seed('voiceNoteStats/vn1', { plays: 3 });
    // 1 · cheating
    await ok('cheat mod reads the tamper alerts', get(ref(db('q1'), 'tamper')));
    await ok('cheat mod clears one', set(ref(db('q1'), 'tamper/tm1'), null));
    await ok('cheat mod reads a study log', get(ref(db('q1'), 'studyLog/k1')));
    await ok('cheat mod reads the phones', get(ref(db('q1'), 'users/k1/dev')));
    await no('cheat mod reads the whole record', get(ref(db('q1'), 'users/k1')));
    await ok('cheat mod reads the scores, warnings and appeals', Promise.all([get(ref(db('q1'), 'cheatScore')), get(ref(db('q1'), 'warns')), get(ref(db('q1'), 'appeals')), get(ref(db('q1'), 'cheatWatch')), get(ref(db('q1'), 'timerStop'))]));
    await ok('cheat mod warns a student (logged)', update(ref(db('q1')), { 'warns/k1': { at: TS, k: 'warn', n: 1, m: 'انذار' }, 'auditLog/cq1': { at: TS, by: { t: 'mod', u: 'q1' }, k: 'penal', uid: 'k1' } }));
    await ok('cheat mod puts the cheater badge', update(ref(db('q1')), { 'warns/k1': { at: TS, k: 'cheat', n: 3 }, 'marks/k1/c': true }));
    await no('cheat mod zeroes a day (the admin\'s)', set(ref(db('q1'), 'warns/k1'), { at: now, k: 'zero', n: 2 }));
    await no('cheat mod takes minutes away', update(ref(db('q1')), { 'userActivity/k1/2026-12-26/minutes': 0 }));
    await no('cheat mod bans (not their section)', update(ref(db('q1')), { 'warns/k1': { at: TS, k: 'ban', n: 4 } }));
    await no('cheat mod badges another mod', set(ref(db('q1'), 'marks/q5/c'), true));
    await no('cheat mod warns the admin', set(ref(db('q1'), 'warns/boss3'), { at: now, k: 'warn', n: 1 }));
    await ok('cheat mod ends a timer', set(ref(db('q1'), 'timerStop/k1'), { at: TS, m: 'انتهت' }));
    await ok('cheat mod clears a score', update(ref(db('q1')), { 'cheatWatch/ok/k1': { at: now }, 'cheatScore/k1': null }));
    await ok('cheat mod writes a scan result', set(ref(db('q1'), 'cheatScore/k1'), { s: 20, at: now }));
    await no('cheat mod changes who gets the alerts', set(ref(db('q1'), 'cheatWatch/cfg/to/q1'), true));
    await ok('cheat mod answers an appeal', update(ref(db('q1')), { 'appeals/k1/st': 'no', 'appeals/k1/re': 'باقية' }));
    await no('cheat mod writes an appeal of their own', set(ref(db('q1'), 'appeals/zz1'), { uid: 'zz1', at: now, k: 'warn', t: 'نص طويل', st: 'new' }));
    await ok('cheat mod reads and clears the errors', get(ref(db('q1'), 'errors')).then(() => set(ref(db('q1'), 'errors/e1'), null)));
    await ok('cheat mod clears all errors', set(ref(db('q1'), 'errors'), null));
    await no('cheat mod writes a fake error list', set(ref(db('q1'), 'errors'), { a: { msg: 'x', n: 1 } }));
    await no('cheat mod gives points', set(ref(db('q1'), 'users/k1/points'), 9999));
    // 5 · study content
    await ok('study mod publishes a handout', update(ref(db('q5')), { 'resources/r1': { id: 'r1', title: 'ملزمة' }, 'resourceFiles/r1': 'data:application/pdf;base64,AAAA' }));
    await ok('study mod uploads a big handout in pieces', set(ref(db('q5'), 'resourceFiles/r2/0'), 'AAAA'));
    await ok('study mod adds an exam and its file', update(ref(db('q5')), { 'exams/x1': { id: 'x1', t: 'امتحان' }, 'examFiles/x1/0': 'AAAA', 'examSrc/x1/0': 'نص' }));
    await ok('study mod reads an exam source', get(ref(db('q5'), 'examSrc/x1')));
    await ok('study mod adds to the exam table', set(ref(db('q5'), 'examSchedule/e1'), { id: 'e1', subject: 'رياضيات' }));
    await ok('study mod sets the admission numbers', set(ref(db('q5'), 'admission'), { outside: 1, at: now }));
    await ok('study mod reads the suggested places', get(ref(db('q5'), 'spotsPending')));
    await ok('study mod approves a place', update(ref(db('q5')), { 'spots/sp1': { n: 'مكتبة', g: 'بغداد', t: 'lib', lat: 33.3, lng: 44.4, by: 'k1', at: now }, 'spotImgs/sp1': 'data:x', 'spotsPending/sp1': null, 'spotsPendingImgs/sp1': null }));
    await ok('study mod deletes a place with its ratings', update(ref(db('q5')), { 'spots/sp1': null, 'spotImgs/sp1': null, 'spotRates/sp1': null, 'spotHere/sp1': null }));
    await no('study mod pays the 50 points', set(ref(db('q5'), 'users/k1/points'), 150));
    await no('study mod wipes all handouts', set(ref(db('q5'), 'resources'), null));
    await no('study mod writes news', set(ref(db('q5'), 'news/7'), { id: 7, title: 'x' }));
    await ok('study mod tells everyone about a handout', set(ref(db('q5'), 'notifications/r1'), { id: 'r1', title: 'ملزمة' }));
    await no('study mod deletes a notification', (async () => { await seed('notifications/nq', { id: 1 }); await set(ref(db('q5'), 'notifications/nq'), null); })());
    // 6 · orders
    await no('orders mod reads the orders (they hold phones and addresses: the Worker gives them without)', get(ref(db('q6'), 'shopOrders')));
    await no('orders mod reads one order', get(ref(db('q6'), 'shopOrders/o1')));
    await no('orders mod reads a phone', get(ref(db('q6'), 'shopOrders/o1/phone')));
    await ok('orders mod moves an order on', set(ref(db('q6'), 'shopOrders/o1/st'), 'prep'));
    await ok('orders mod cancels a cash order', set(ref(db('q6'), 'shopOrders/o1/st'), 'cancel'));
    await no('orders mod cancels a points order (the refund is the admin\'s)', set(ref(db('q6'), 'shopOrders/o2/st'), 'cancel'));
    await ok('orders mod marks a points order sent', set(ref(db('q6'), 'shopOrders/o2/st'), 'sent'));
    await no('orders mod marks an order refunded', set(ref(db('q6'), 'shopOrders/o2/refunded'), true));
    await no('orders mod deletes an order', set(ref(db('q6'), 'shopOrders/o1'), null));
    await no('orders mod changes the price', set(ref(db('q6'), 'shopOrders/o2/totalP'), 1));
    await no('orders mod changes the store', set(ref(db('q6'), 'shop/items/z'), { n: 'x' }));
    // 7 · communication
    await ok('comms mod sends a notification', set(ref(db('q7'), 'notifications/n9'), { id: 'n9', title: 'تنبيه' }));
    await ok('comms mod removes one', set(ref(db('q7'), 'notifications/n9'), null));
    await ok('comms mod schedules a push', set(ref(db('q7'), 'pushSchedule/p1'), { title: 'x', at: now + 3600000 }));
    await ok('comms mod reads the schedule', get(ref(db('q7'), 'pushSchedule')));
    await ok('comms mod adds a motivation plan and template', update(ref(db('q7')), { 'motivPlans/p1': { t: 'x' }, 'motivTemplates/t1': { t: 'x' } }));
    await ok('comms mod publishes the voice note', update(ref(db('q7')), { voiceNote: { id: 'vn2', title: 'x' }, 'voiceNoteAudio/vn2': 'data:audio/webm;base64,AAAA' }));
    await ok('comms mod sees who listened', get(ref(db('q7'), 'voiceListeners/vn1')));
    await ok('comms mod removes an old voice note', update(ref(db('q7')), { 'voiceNoteAudio/vn1': null, 'voiceNoteStats/vn1': null, 'voiceListeners/vn1': null }));
    await ok('comms mod sets the forest bots', set(ref(db('q7'), 'forestConfig/bots'), { on: true }));
    await ok('comms mod bakes the bots\' trees', set(ref(db('q7'), 'forest/govs/bg'), { t: 50, m: 900 }));
    await ok('comms mod sets the war bots', update(ref(db('q7')), { 'govWarConfig/bots': { on: true }, 'govWar/2026-12-26/bg': { sessions: 9, minutes: 500 } }));
    await no('comms mod changes the site settings', set(ref(db('q7'), 'siteConfig/tutorUrl'), 'https://evil'));
    await no('comms mod gives points', set(ref(db('q7'), 'users/k1/points'), 1));
    await no('comms mod bans', set(ref(db('q7'), 'bannedUsers/k1'), { by: 'q7' }));
    await no('comms mod reads the reports', get(ref(db('q7'), 'reports')));
    // none of them climbs; switched off, all stops
    for (const m of ['q1', 'q5', 'q6', 'q7']) {
        await no(m + ' opens another section for themselves', set(ref(db(m), 'mods/' + m + '/p/secNews'), true));
        await no(m + ' reads the codes', get(ref(db(m), 'topupCodes')));
        await no(m + ' reads the whole database', get(ref(db(m), '/')));
        await no(m + ' adds a moderator', set(ref(db(m), 'mods/k1'), { on: true, p: { secCheat: true }, at: now }));
    }
    await no('switched-off mod reads the orders', get(ref(db('qoff'), 'shopOrders')));
    await no('switched-off mod publishes a handout', set(ref(db('qoff'), 'resources/r9'), { id: 'r9', title: 'x' }));
    await no('switched-off mod warns', set(ref(db('qoff'), 'warns/k1'), { at: now, k: 'warn', n: 1 }));
    await no('switched-off mod sends a notification', set(ref(db('qoff'), 'notifications/n10'), { id: 'n10', title: 'x' }));
    await no('a moderator gets an unknown permission', set(ref(db('adm'), 'mods/q1/p/secEverything'), true));
    await ok('the admin opens a new section', set(ref(db('adm'), 'mods/q1/p/secStudy'), true));
}

// ----- سلة المحذوفات (trash) -----
{
    await seed('mods/tr1', { on: true, p: { secNews: true }, at: now });
    await seed('mods/troff', { on: false, p: { secNews: true }, at: now });
    await seed('news/tn1', { id: 1, title: 'خبر' });
    await ok('a moderator\'s removal goes to the bin in the same write', update(ref(db('tr1')), { 'news/tn1': null, 'trash/b1': { p: 'news/tn1', v: JSON.stringify({ id: 1, title: 'خبر' }), by: 'tr1', n: 'x', at: TS } }));
    await ok('a too-big one is only noted', set(ref(db('tr1'), 'trash/b2'), { p: 'resourceFiles/x', big: true, by: 'tr1', at: TS }));
    await no('a line in someone else\'s name', set(ref(db('tr1'), 'trash/b3'), { p: 'news/x', by: 'tr2', at: TS }));
    await no('an old time', set(ref(db('tr1'), 'trash/b4'), { p: 'news/x', by: 'tr1', at: now - 100000 }));
    await no('a moderator rubs out a bin line', set(ref(db('tr1'), 'trash/b1'), null));
    await no('a moderator changes a bin line', set(ref(db('tr1'), 'trash/b1/v'), '{}'));
    await no('a moderator reads the bin', get(ref(db('tr1'), 'trash')));
    await no('a student writes in the bin', set(ref(db('u1'), 'trash/b5'), { p: 'news/x', by: 'u1', at: TS }));
    await no('a switched-off moderator writes in the bin', set(ref(db('troff'), 'trash/b6'), { p: 'news/x', by: 'troff', at: TS }));
    await no('extra fields', set(ref(db('tr1'), 'trash/b7'), { p: 'news/x', by: 'tr1', at: TS, x: 1 }));
    await ok('the admin reads the bin', get(ref(db('adm'), 'trash')));
    await ok('the admin puts a news back and empties its line', update(ref(db('adm')), { 'news/tn1': { id: 1, title: 'خبر' }, 'trash/b1': null }));
}

// ----- الهدية اليومية (the daily gift) -----
{
    const D = '2026-12-27', P = 'giftDraw/g1/' + D;
    await seed('users/g1', { fullName: 'g', points: 50 });
    await no('student draws their own gift', set(ref(db('g1'), P), { pts: 100, s: 1, at: now }));
    await no('student moves their own 24 h', set(ref(db('g1'), 'giftLast/g1'), { at: 0, s: 1 }));
    await seed(P, { pts: 25, s: 3, at: now });
    await seed('giftLast/g1', { at: now, s: 3 });
    await ok('owner reads own gift and last time', Promise.all([get(ref(db('g1'), P)), get(ref(db('g1'), 'giftLast/g1'))]));
    await no('other reads the gift', get(ref(db('g2'), P)));
    await no('claim more than the gift', U('g1', { 'users/g1/points': 100, 'users/g1/pc': P, [P + '/c']: true }));
    await no('raise points without marking the gift', U('g1', { 'users/g1/points': 75, 'users/g1/pc': P }));
    await no('change the gift while claiming', U('g1', { 'users/g1/points': 1050, 'users/g1/pc': P, [P + '/c']: true, [P + '/pts']: 1000 }));
    await no('change the run while claiming', U('g1', { 'users/g1/points': 75, 'users/g1/pc': P, [P + '/c']: true, [P + '/s']: 7 }));
    await ok('claim the gift (outside the daily points limit)', U('g1', { 'users/g1/points': 75, 'users/g1/pc': P, [P + '/c']: true }));
    await no('claim it again', U('g1', { 'users/g1/points': 100, 'users/g1/pc': P, [P + '/c']: true }));
    await no('unclaim it', set(ref(db('g1'), P + '/c'), false));
    await no('delete the gift', set(ref(db('g1'), P), null));
    await no('claim someone else gift', (async () => { await seed('users/g2', { points: 0 }); await seed('giftDraw/g3/' + D, { pts: 100, s: 1, at: now }); await U('g2', { 'users/g2/points': 100, 'users/g2/pc': 'giftDraw/g3/' + D, ['giftDraw/g3/' + D + '/c']: true }); })());
    await no('a made-up path in pc', U('g1', { 'users/g1/points': 175, 'users/g1/pc': 'giftDraw/g1/x', ['giftDraw/g1/x/c']: true }));
    await ok('guest reads the gift settings', get(ref(db(null), 'gift/cfg')));
    await no('student changes the gift prizes', set(ref(db('g1'), 'gift/cfg/p/0'), { n: 1000, w: 100 }));
    await ok('admin sets the gift', set(ref(db('adm'), 'gift/cfg'), { on: true, auto: true, x7: true, p: [{ n: 5, w: 40 }, { n: 10, w: 30 }, { n: 25, w: 20 }, { n: 50, w: 8 }, { n: 100, w: 2 }] }));
    await no('admin sets a prize too big', set(ref(db('adm'), 'gift/cfg/p/0'), { n: 5000, w: 1 }));
    await no('admin sets a zero chance', set(ref(db('adm'), 'gift/cfg/p/0'), { n: 5, w: 0 }));
    await no('student reads the gift counts', get(ref(db('g1'), 'giftStat')));
    await ok('admin reads the gift counts', get(ref(db('adm'), 'giftStat')));
}

// ----- a record always has a name (no bare accounts) -----
{
    await no('a new record without a name', set(ref(db('bz1'), 'users/bz1/points'), 0));
    await no('a phone id on a missing record', set(ref(db('bz1'), 'users/bz1/dev/abcabcabcabcabcabc1'), now));
    await no('a streak on a missing record', update(ref(db('bz1'), 'users/bz1'), { loginStreak: 1, lastLoginDate: '2026-12-27', grade: 'scientific' }));
    await ok('sign-up writes the name with the rest', update(ref(db('bz1'), 'users/bz1'), { fullName: 'طالب جديد', governorate: 'بغداد', phone: '07801234567', email: 'a@b.iq', studentNumber: '12121', points: 0, balance: 0, loginStreak: 0 }));
    await ok('then other fields', set(ref(db('bz1'), 'users/bz1/dev/abcabcabcabcabcabc1'), now));
    await no('the name emptied', set(ref(db('bz1'), 'users/bz1/fullName'), ''));
    await no('the name removed', set(ref(db('bz1'), 'users/bz1/fullName'), null));
    await seedRaw('users/bz2', { points: 360, grade: 'scientific', loginStreak: 1 });
    await no('a bare record takes no more writes', set(ref(db('bz2'), 'users/bz2/loginStreak'), 2));
    await ok('a bare record is completed (name first, points kept)', update(ref(db('bz2'), 'users/bz2'), { fullName: 'علي', governorate: 'بغداد', phone: '07801234560', studentNumber: '34343' }));
    await seedRaw('users/bz3', { points: 5 });
    await ok('the panel edits a bare record', set(ref(db('adm'), 'users/bz3/points'), 10));
    await ok('the student deletes their whole record', set(ref(db('bz1'), 'users/bz1'), null));
}

// ----- خزنة Premium (the vault) -----
{
    const P = 'vaultOpen/v1/mk3x9a1b2c', Q = 'vaultOpen/v1/mk3x9a1zzz';
    await seed('users/v1', { fullName: 'v', points: 50 });
    await no('student writes their own open', set(ref(db('v1'), P), { p: 'pt', n: '250 نقطة', k: 'pts', pts: 250, at: now }));
    await no('student gives themselves tickets', set(ref(db('v1'), 'vaultTk/v1'), { n: 99 }));
    await seed(P, { p: 'pt', n: '250 نقطة', k: 'pts', pts: 250, r: 3, a: 'coins', at: now });
    await seed(Q, { p: 'ph', n: 'Galaxy A55', k: 'ship', pts: 0, r: 0, a: 'phone', at: now });
    await seed('vaultTk/v1', { n: 3, last: '2026-12-27', at: now });
    await ok('owner reads own tickets and opens', Promise.all([get(ref(db('v1'), 'vaultTk/v1')), get(ref(db('v1'), 'vaultOpen/v1'))]));
    await no('other reads the opens', get(ref(db('v2'), 'vaultOpen/v1')));
    await no('other reads the tickets', get(ref(db('v2'), 'vaultTk/v1')));
    await no('claim more than the prize', U('v1', { 'users/v1/points': 400, 'users/v1/pc': P, [P + '/c']: true }));
    await no('raise points without marking it', U('v1', { 'users/v1/points': 300, 'users/v1/pc': P }));
    await no('change the prize while claiming', U('v1', { 'users/v1/points': 1050, 'users/v1/pc': P, [P + '/c']: true, [P + '/pts']: 1000 }));
    await ok('claim the points', U('v1', { 'users/v1/points': 300, 'users/v1/pc': P, [P + '/c']: true }));
    await no('claim it again', U('v1', { 'users/v1/points': 550, 'users/v1/pc': P, [P + '/c']: true }));
    await no('a phone prize paid as points', U('v1', { 'users/v1/points': 400, 'users/v1/pc': Q, [Q + '/c']: true }));
    await no('the student marks their phone sent', set(ref(db('v1'), Q + '/st'), 'done'));
    await no('delete an open', set(ref(db('v1'), Q), null));
    await ok('guest reads the vault settings and the winners', Promise.all([get(ref(db(null), 'vault/cfg')), get(ref(db(null), 'vaultWins'))]));
    await no('student changes the stock', set(ref(db('v1'), 'vault/cfg/p/ph/left'), 100));
    await no('student reads the requests', get(ref(db('v1'), 'vaultReq')));
    await no('student writes a winner', set(ref(db('v1'), 'vaultWins/x'), { nm: 'v', p: 'Galaxy', at: now }));
    await ok('admin sets the vault and a photo', update(ref(db('adm')), { 'vault/cfg': { on: true, hrs: 10, cost: 2, wk: 3, p: { ph: { n: 'Galaxy', k: 'ship', w: 1, r: 0, left: 1 } } }, 'vaultImg/ph': 'data:image/jpeg;base64,AAAA' }));
    await no('a photo that is not a picture', set(ref(db('adm'), 'vaultImg/ph'), 'http://x'));
    await ok('admin moves a request along', update(ref(db('adm')), { 'vaultReq/mk3x9a1zzz/st': 'way', [Q + '/st']: 'way' }));
}

// رتب الطالب وشاراته: written by the Worker only; the student picks which of the earned badges to show
{
    const H = 'studentHonors/q1', T = { '.sv': 'timestamp' };
    await seed(H, { v: 1, earned: 1250, awards: { bronze: 0, silver: 0, gold: 0, p1k: 0, week: 5 }, minutes: 9, friends: 1 });
    await seed('honorIndex', { q1: 1250 }); await seed('honorState/q1', { e: 1250 });
    for (const [n, p, v] of [['the total', H + '/earned', 9e6], ['a badge', H + '/awards/million', 0], ['a date', H + '/awards/week', 1], ['the minutes', H + '/minutes', 9e4], ['the index', 'honorIndex/q1', 9e6],
        ['the book', 'honorState/q1/e', 9e6], ['the server\'s prizes', 'honorGain/q1/t', 9e6], ['the whole record', H, null], ['its version', H + '/v', 2]]) await no('student writes ' + n, set(ref(db('q1'), p), v));
    await ok('pins three earned badges', set(ref(db('q1'), H + '/pins'), ['week', 'gold', 'p1k']));
    await ok('pins one', set(ref(db('q1'), H + '/pins'), ['gold']));
    await no('pins a badge not earned', set(ref(db('q1'), H + '/pins'), ['million']));
    await no('pins the same twice', set(ref(db('q1'), H + '/pins'), ['gold', 'gold']));
    await no('pins the same first and last', set(ref(db('q1'), H + '/pins'), ['gold', 'week', 'gold']));
    await no('pins the same second and last', set(ref(db('q1'), H + '/pins'), ['p1k', 'week', 'week']));
    await no('pins four', set(ref(db('q1'), H + '/pins'), ['week', 'gold', 'p1k', 'silver']));
    await no('pins a number', set(ref(db('q1'), H + '/pins'), [1]));
    await no('pins from the second place', set(ref(db('q1'), H + '/pins/2'), 'week'));
    await no('someone else pins', set(ref(db('q2'), H + '/pins'), ['gold']));
    await no('pins before there is a record', set(ref(db('q2'), 'studentHonors/q2/pins'), ['bronze']));
    await ok('clears the pins', set(ref(db('q1'), H + '/pins'), null));
    await ok('another student reads it', get(ref(db('q2'), H))); await ok('and the index', get(ref(db('q2'), 'honorIndex')));
    await no('not signed in', get(ref(db(null), H))); await no('nor the index', get(ref(db(null), 'honorIndex')));
    await no('nobody reads the book', get(ref(db('q1'), 'honorState/q1'))); await no('nor all records at once', get(ref(db('q2'), 'studentHonors')));
    await seed('blockedUsers/q1/q3', { blockedAt: 1 });
    await no('the blocked one', get(ref(db('q3'), H))); await ok('the owner still', get(ref(db('q1'), H)));
    await seed('studentHonors/q3', { v: 1, earned: 5, awards: { bronze: 0 } }); await seed('honorIndex/q3', 5);
    await no('and the one who blocked', get(ref(db('q1'), 'studentHonors/q3')));
    await seed('honorIndex/q1', null); await no('an account not in public', get(ref(db('q2'), H))); await ok('its owner reads it', get(ref(db('q1'), H)));
    // requests between two students, one of them blocked
    const req = (a, b) => ({ [`friendRequests/${b}/${a}`]: { fromUid: a, fromName: a }, [`sentFriendRequests/${a}/${b}`]: { toUid: b } });
    await no('a blocked student asks', U('q3', req('q3', 'q1'))); await no('asking the one I blocked', U('q1', req('q1', 'q3')));
    await no('the request alone', set(ref(db('q3'), 'friendRequests/q1/q3'), { fromUid: 'q3' })); await no('the sent side alone', set(ref(db('q3'), 'sentFriendRequests/q3/q1'), { toUid: 'q1' }));
    await ok('two others', U('q2', req('q2', 'q1'))); await ok('takes it back', U('q2', { 'friendRequests/q1/q2': null, 'sentFriendRequests/q2/q1': null }));
    await ok('asks again', U('q2', req('q2', 'q1')));
    const F = { 'friends/q1/q2': { uid: 'q2' }, 'friends/q2/q1': { uid: 'q1' }, 'friendRequests/q1/q2': null, 'sentFriendRequests/q2/q1': null };
    await seed('blockedUsers/q2/q1', { blockedAt: 1 }); await no('accepting after a block', U('q1', F)); await ok('refusing it still works', U('q1', { 'friendRequests/q1/q2': null, 'sentFriendRequests/q2/q1': null }));
    await seed('blockedUsers/q2/q1', null); await no('a friend who never asked', set(ref(db('q1'), 'friends/q1/q2'), { uid: 'q2' }));
    await ok('asks once more', U('q2', req('q2', 'q1'))); await ok('accepted, all in one', U('q1', F));
    await ok('my own list: a new name', set(ref(db('q1'), 'friends/q1/q2'), { uid: 'q2', name: 'n' }));
    await ok('blocks and leaves both lists', U('q1', { 'blockedUsers/q1/q2': { blockedAt: 1 }, 'friends/q1/q2': null, 'friends/q2/q1': null }));
    // the day's counter moves only with the points
    await seed('users/q5', { points: 100, pAt: 1, pw: now - 1000, pn: 50 });
    await no('the counter alone', set(ref(db('q5'), 'users/q5/pn'), 1500)); await no('the counter while spending', U('q5', { 'users/q5/points': 40, 'users/q5/pn': 90 }));
    await no('more than the points', U('q5', { 'users/q5/points': 110, 'users/q5/pAt': now, 'users/q5/pn': 160, 'users/q5/pw': now - 1000 }));
    await ok('with the points', U('q5', { 'users/q5/points': 110, 'users/q5/pAt': now, 'users/q5/pn': 60, 'users/q5/pw': now - 1000 }));
    await ok('spending', U('q5', { 'users/q5/points': 10, 'users/q5/ps': 'x:1' }));
    await seed('users/q6', { points: 100, pAt: 1, pw: now - 9e7, pn: 1500 });
    await no('a new day with the old counter', set(ref(db('q6'), 'users/q6/pw'), T)); await no('a new day, points spent, a counter', U('q6', { 'users/q6/points': 50, 'users/q6/pw': T, 'users/q6/pn': 700 }));
    await ok('a new day with its first points', U('q6', { 'users/q6/points': 130, 'users/q6/pAt': now, 'users/q6/pw': T, 'users/q6/pn': 30 }));
    // a match can't be written finished
    const room = { host: 'q1', hn: 'a', subj: 'phys', n: 7, at: now, qs: qsOk() };
    await no('a room with a guest in it', set(ref(db('q1'), 'duelRooms/aaa111'), { ...room, guest: 'q2' }));
    await no('a room already started', set(ref(db('q1'), 'duelRooms/aaa111'), { ...room, startAt: now }));
    await no('a room with answers', set(ref(db('q1'), 'duelRooms/aaa111'), { ...room, p: { q1: { ans: { 0: { i: 1, t: 5 } } } } }));
    await ok('an empty one', set(ref(db('q1'), 'duelRooms/aaa111'), room));
}

// ---------- the profile photo: only the server changes it ----------
{
    const X = 'data:image/jpeg;base64,/9j/' + 'A'.repeat(300), ui = 'https://ui-avatars.com/api/?name=%D8%B9%D9%84%D9%8A&background=2563EB&color=fff&size=200', goo = 'https://lh3.googleusercontent.com/a/ACg8ocK=s96-c';
    const U = (who, v) => update(ref(db(who)), v), seed = (p, v) => env.withSecurityRulesDisabled((c) => set(ref(c.database(), p), v));
    const make = (u, avatar) => ({ fullName: 'علي حسن', governorate: 'بغداد', phone: '', email: u + '@x.y', avatar, grade: 'scientific', studentNumber: '123', points: 0, balance: 0, updatedAt: { '.sv': 'timestamp' } });
    // signing up, as the app and the website do it: the record, then the row of the ranking
    for (const [u, a] of [['ph1', ui], ['ph2', goo]]) {
        await ok('a new account with its first picture', update(ref(db(u), 'users/' + u), make(u, a)));
        await ok('its row in the ranking', update(ref(db(u), 'leaderboard/' + u), { name: 'علي', avatar: a, grade: 'scientific', weeklyChange: 0, points: 0 }));
    }
    for (const [n, a] of [['a picture of its own', X], ['a link', 'https://evil.example/x.jpg'], ['a link that looks right', 'https://ui-avatars.com.evil.example/api/?name=x'], ['another site of Google', 'https://lh3.googleusercontent.com.evil.example/a/x']])
        await no('a new account with ' + n, update(ref(db('ph3'), 'users/ph3'), make('ph3', a)));
    await ok('a bare record is completed', seed('users/ph4', { points: 3 }).then(() => update(ref(db('ph4'), 'users/ph4'), { fullName: 'علي', avatar: ui })));
    // afterwards
    await seed('users/ph1/avatar', X); await seed('leaderboard/ph1/avatar', 'data:image/jpeg;base64,/9j/BB'); await seed('profileMedia/ph1', { r: 3, a: { i: 'x', m: true }, v: { s: 'pending', t: 'cover' } });
    for (const [n, v] of [['another picture', X + 'B'], ['a link', 'https://evil.example/x.gif'], ['the letters again', ui], ['Google\'s', goo], ['nothing', null], ['an empty text', ''], ['a number', 5]]) await no('the photo becomes ' + n, set(ref(db('ph1'), 'users/ph1/avatar'), v));
    await no('...inside a larger write', U('ph1', { 'users/ph1/fullName': 'علي', 'users/ph1/avatar': ui }));
    await no('...from somebody else', set(ref(db('ph2'), 'users/ph1/avatar'), X));
    await no('the whole record with another photo', set(ref(db('ph1'), 'users/ph1'), make('ph1', ui)));
    await no('the ranking: another picture', set(ref(db('ph1'), 'leaderboard/ph1/avatar'), X + 'C')); await no('the ranking: a link', set(ref(db('ph1'), 'leaderboard/ph1/avatar'), ui));
    await no('the whole row with another picture', set(ref(db('ph1'), 'leaderboard/ph1'), { name: 'علي', avatar: 'https://evil.example/x.gif' }));
    await ok('the ranking: the record\'s own', set(ref(db('ph1'), 'leaderboard/ph1/avatar'), X));
    await seed('users/ph1/avatar', X + 'D'.repeat(9000)); await no('...but not a large one', set(ref(db('ph1'), 'leaderboard/ph1/avatar'), X + 'D'.repeat(9000)));
    // everything else about the profile works as before
    await ok('the name and the stage', U('ph1', { 'users/ph1/fullName': 'علي حسين', 'users/ph1/grade': 'literary', 'users/ph1/updatedAt': { '.sv': 'timestamp' }, 'pub/ph1/n': 'علي حسين', 'pub/ph1/g': 'بغداد' }));
    await ok('the ranking\'s name', update(ref(db('ph1'), 'leaderboard/ph1'), { name: 'علي حسين', grade: 'literary' }));
    await ok('the website\'s write with the same photo', update(ref(db('ph1'), 'users/ph1'), { fullName: 'علي', avatar: X + 'D'.repeat(9000), weeklyChange: 0 }));
    await seed('users/ph2/avatar', null); await ok('no photo stays no photo', update(ref(db('ph2'), 'users/ph2'), { fullName: 'علي', avatar: '' })); await no('...and is not chosen again by hand', set(ref(db('ph2'), 'users/ph2/avatar'), goo));
    // the card and the strikes
    for (const [n, p, v] of [['the card', 'profileMedia/ph1', { r: 99 }], ['a link in it', 'profileMedia/ph1/a', { i: 'y', m: false }], ['the review', 'profileMedia/ph1/v', null], ['a strike', 'photoStrikes/ph1/x', { at: 1 }], ['no strikes', 'photoStrikes/ph1', null], ['every card', 'profileMedia', null], ['a warning', 'warns/ph1', { at: 1, k: 'warn' }]]) await no('a student writes ' + n, set(ref(db('ph1'), p), v));
    await ok('my own card', get(ref(db('ph1'), 'profileMedia/ph1'))); await no('another student\'s, with its review', get(ref(db('ph2'), 'profileMedia/ph1'))); await no('all of them', get(ref(db('ph2'), 'profileMedia'))); await no('the strikes', get(ref(db('ph1'), 'photoStrikes/ph1')));
    await ok('the panel reads the strikes', get(ref(db('adm'), 'photoStrikes'))); await ok('the panel removes a photo', update(ref(db('adm')), { 'users/ph1/avatar': null, 'leaderboard/ph1/avatar': null }));
    await ok('the panel makes it small', set(ref(db('adm'), 'leaderboard/ph1/avatar'), X));
    await ok('the account is deleted', U('ph1', { 'leaderboard/ph1': null, 'pub/ph1': null })); await ok('...and its record', set(ref(db('ph1'), 'users/ph1'), null));
}

// ---------- باركود هدية ----------
{
    const T = { '.sv': 'timestamp' }, U = (who, v) => update(ref(db(who)), v), seed = (p, v) => env.withSecurityRulesDisabled((c) => set(ref(c.database(), p), v));
    const code = (n) => 'PT-GIFT-TEST-000' + n, B = 'giftbatch01', row = (i) => ({ points: 700, used: false, createdAt: T, g: B, i });
    const make = { ['giftBatches/' + B]: { n: 'هدايا', p: 700, c: 4, at: T }, ...Object.fromEntries([1, 2, 3, 4].map((i) => ['pointCodes/' + code(i), row(i)])) };
    await seed('users/ga', { fullName: 'أ', points: 100 }); await seed('users/gb', { fullName: 'ب', points: 50 }); await seed('mods/gm', { on: true, p: { secOrders: true, secStudy: true, secComms: true } });
    await no('a student makes a group', U('ga', make)); await no('a moderator makes a group', U('gm', make)); await no('a guest makes a group', U(null, make));
    await no('a code whose points differ from its group', U('adm', { ...make, ['pointCodes/' + code(4)]: { ...row(4), points: 900 } })); await no('a code of no group', set(ref(db('adm'), 'pointCodes/' + code(1)), { ...row(1), g: 'nogroup123' }));
    await ok('the admin makes the group and its codes in one write', U('adm', make));
    await no('a student lists the groups', get(ref(db('ga'), 'giftBatches'))); await no('a moderator lists them', get(ref(db('gm'), 'giftBatches'))); await no('a student lists the codes', get(ref(db('ga'), 'pointCodes')));
    const take = (u, was, i, more) => { const p = 'pointCodes/' + code(i); return { [p + '/used']: true, [p + '/usedBy']: u, [p + '/usedAt']: T, ['users/' + u + '/points']: was + 700, ['users/' + u + '/pc']: p, ['leaderboard/' + u + '/points']: was + 700, ...more }; };
    await no('used with no points', U('ga', { ['pointCodes/' + code(1) + '/used']: true, ['pointCodes/' + code(1) + '/usedBy']: 'ga' }));
    await no('used with fewer points', U('ga', take('ga', 0, 1))); await no('more points than it has', U('ga', take('ga', 200, 1)));
    await no('points with no code', U('ga', { 'users/ga/points': 800, 'users/ga/pc': 'pointCodes/' + code(1) }));
    await no('two codes for one', U('ga', { ...take('ga', 100, 1), ...take('ga', 100, 2) }));
    await no('moved to another group', U('ga', take('ga', 100, 1, { ['pointCodes/' + code(1) + '/g']: 'other12345' }))); await no('for somebody else', U('ga', take('gb', 50, 1)));
    // two students, the same code, the same moment
    const two = await Promise.allSettled([U('ga', take('ga', 100, 1)), U('gb', take('gb', 50, 1))]), won = two.filter((x) => x.status === 'fulfilled').length;
    const [pa, pb, used] = await Promise.all([get(ref(db('adm'), 'users/ga/points')), get(ref(db('adm'), 'users/gb/points')), get(ref(db('adm'), 'pointCodes/' + code(1)))]).then((r) => r.map((x) => x.val()));
    await (won === 1 && pa + pb === 150 + 700 && (used.usedBy === 'ga' ? pa === 800 : pb === 750) ? ok : no)('one of two students at once', Promise.resolve());
    const w = used.usedBy, other = w === 'ga' ? 'gb' : 'ga', wp = w === 'ga' ? 800 : 750, op = w === 'ga' ? 50 : 100;
    await no('again by the same student', U(w, take(w, wp, 1))); await no('again by the other', U(other, take(other, op, 1)));
    // one student on two phones: the same code twice at once
    const same = await Promise.allSettled([U(other, take(other, op, 2)), U(other, take(other, op, 2))]);
    await (same.filter((x) => x.status === 'fulfilled').length === 1 && (await get(ref(db('adm'), 'users/' + other + '/points'))).val() === op + 700 ? ok : no)('the same scan twice adds once', Promise.resolve());
    await no('freed again', set(ref(db(w), 'pointCodes/' + code(1) + '/used'), false)); await no('deleted by a student', set(ref(db(w), 'pointCodes/' + code(3)), null));
    // the codes made before this still work, from the website and every version of the app
    await seed('pointCodes/PT-OLD1-OLD1-OLD1', { points: 300, used: false, createdAt: 5 });
    await ok('an old code', U(w, { 'pointCodes/PT-OLD1-OLD1-OLD1/used': true, 'pointCodes/PT-OLD1-OLD1-OLD1/usedBy': w, 'pointCodes/PT-OLD1-OLD1-OLD1/usedAt': 1790000000000, ['users/' + w + '/points']: wp + 300, ['users/' + w + '/pc']: 'pointCodes/PT-OLD1-OLD1-OLD1' }));
    await ok('the admin deletes an unused one', set(ref(db('adm'), 'pointCodes/' + code(3)), null));
}

console.log('passed', pass, 'failed', fail);
await env.cleanup();
process.exit(fail ? 1 : 0);
