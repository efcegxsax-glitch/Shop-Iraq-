// Integration test only. All traffic is confined to the local Firebase emulator.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { ref, get, set } from 'firebase/database';
import { teamDuel, dueDuels, monthEnd } from '../tutor-worker/src/teamDuel.js';

const projectId = 'demo-isp';
const env = await initializeTestEnvironment({
    projectId,
    database: {
        host: '127.0.0.1', port: 9000,
        rules: readFileSync(new URL('../database.rules.json', import.meta.url), 'utf8'),
    },
});

// Mirror the Worker's conditional writes, including the ETag returned by RTDB.
// This is the fixed loopback endpoint of the demo emulator, never the live DB.
const rootUrl = new URL(ref(env.unauthenticatedContext().database()).toString());
const namespace = rootUrl.searchParams.get('ns') || projectId;
async function request(path, method = 'GET', body, query = '', headers = {}) {
    const url = 'http://127.0.0.1:9000/' + path + '.json?ns=' + encodeURIComponent(namespace) + query;
    const res = await fetch(url, { method, body: JSON.stringify(body),
        headers: { Authorization: 'Bearer owner', 'Content-Type': 'application/json', ...headers } });
    if (res.status === 412) return false;
    assert.ok(res.ok, method + ' ' + path + ' returned ' + res.status);
    return {v: await res.json(), tag: res.headers.get('etag')};
}
const db = {
    ok: true,
    get: async (p, q) => (await request(p, 'GET', undefined, q)).v,
    getE: p => request(p, 'GET', undefined, '', {'X-Firebase-ETag': 'true'}),
    putIf: async (p, v, tag) => !!(await request(p, 'PUT', v, '', {'if-match': tag})),
    put: (p, v) => request(p, 'PUT', v),
    del: p => request(p, 'DELETE'),
    update: v => request('', 'PATCH', v),
};
try {
    await env.clearDatabase();
    const start = Date.now(), end = monthEnd(start);
    for (const uid of ['a', 'b', 'c']) {
        await db.put('users/' + uid, {fullName: uid, points: 9});
        await db.put('leaderboard/' + uid, {points: 9});
    }
    const {room: {id}} = await teamDuel(db, 'a',
        {act: 'create', green: 'Green', red: 'Red', side: 0}, start);
    assert.match(id, /^T[A-F0-9]{8}$/);
    const path = 'teamDuelRooms/' + id;
    assert.equal((await db.get(path)).host, 'a');
    assert.equal(await db.get('duelRooms/' + id), null);
    await teamDuel(db, 'b', {act:'join', id, side:1}, start);
    const student = uid => env.authenticatedContext(uid).database();
    const host = student('a');
    // Verify the SDKs see the exact same namespace and the live quiz still works.
    await db.put('duelRooms/abc123', {host:'a', hn:'Quiz host'});
    assert.equal((await assertSucceeds(get(ref(host, 'duelRooms/abc123/hn')))).val(), 'Quiz host');
    for (const client of [host, student('b'), student('c'), env.unauthenticatedContext().database()]) {
        await assertFails(get(ref(client, path)));
        await assertFails(get(ref(client, path + '/members')));
        await assertFails(set(ref(client, path + '/phase'), 'done'));
    }
    assert.equal((await teamDuel(db, 'a', {act:'start', id}, start)).room.phase, 'live');
    await db.put('studyLog/b/sampleline', {s:start, e:start+300000, m:5, k:'timer', p:1});
    await dueDuels(db, end + 2);
    await Promise.all([dueDuels(db, end + 3), dueDuels(db, end + 4)]);
    await dueDuels(db, end + 1000000);
    for (const balance of ['users/b/points', 'leaderboard/b/points']) {
        assert.equal(await db.get(balance), 2009);
    }
    assert.equal(await db.get('users/a/points'), 9);
    assert.equal((await teamDuel(db, 'b', {act:'state'}, end + 10)).room.reward, 2000);
    console.log('Team room isolation, legacy quiz and exactly-once settlement passed.');
} finally {
    await env.cleanup();
}
