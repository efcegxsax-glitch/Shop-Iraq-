import test from 'node:test';
import assert from 'node:assert/strict';
import { teamDuel, dueDuels, monthEnd, minutes, outcome } from '../src/teamDuel.js';
const t = Date.parse('2026-01-30T22:00:00Z'), min = 60000;
const id = 'T9DEAEF00', path = 'teamDuelRooms/' + id;
const row = (s, m) => ({ s, m, e: s + m * min });
function fixture() {
    const data = {}, versions = {};
    const db = {
        ok: true,
        async get(k) {
            if (k === 'duelDue') return Object.fromEntries(Object.entries(data).filter(([p,v]) => p.startsWith(k+'/') && v).map(([p,v]) => [p.slice(k.length+1),v]));
            if (k.startsWith('pub/') || k.endsWith('/fullName')) return k.split('/')[1];
            return structuredClone(data[k] ?? null);
        },
        async getE(k) { const tag = versions[k]; return { v: await db.get(k), tag }; },
        async put(k,v) { data[k] = structuredClone(v); versions[k] = (versions[k] || 0) + 1; },
        async del(k) { await db.put(k,null); },
        async putIf(k,v,tag) {
            if (versions[k] !== tag) return false;
            await db.put(k,v);
            return true;
        },
        async update(changes) {
            if (db.fail === 'before') throw Error('offline');
            for (const [k,v] of Object.entries(changes)) {
                await db.put(k, v?.['.sv'] ? (data[k] || 0) + v['.sv'].increment : v);
            }
            if (db.fail === 'after') throw Error('no reply');
        },
    };
    const call = (uid, act, side, at=t, opts={}) =>
        teamDuel(db,uid,{act,id,side,green:'الصقور',red:'الأسود',...opts},at,()=>id);
    return {data,db,call};
}

test('one Baghdad calendar month including short February, leap year and year change', () => {
    assert.equal(monthEnd(t), Date.parse('2026-02-27T22:00:00Z'));
    assert.equal(monthEnd(Date.UTC(2024,0,31)), Date.UTC(2024,1,29));
    assert.equal(monthEnd(Date.UTC(2026,11,23)), Date.UTC(2027,0,23));
});
test('only completed, in-period, non-overlapping minutes, exact averages', () => {
    assert.equal(minutes([row(t-10*min,15),row(t+2*min,6),row(t+2*min,6),{s:t,e:t+1,m:20},row(t+9*min,2)],t,t+10*min),8);
    const m = (side, minutes) => ({side,minutes});
    assert.equal(outcome([m(0,3),m(0,4),m(1,4)]),1);
    assert.equal(outcome([m(0,3),m(0,5),m(1,4)]),-1);
});
test('membership, invites, privacy, open seats, cancellation and both team limits', async () => {
    const {call,data}=fixture();
    assert.equal((await call('a','create',0,t,{red:'الصقور'})).error,'names');
    await call('a','create',0);
    assert.equal((await call('a','start')).error,'empty');
    assert.equal((await call('b','start')).error,'host');
    assert.equal((await call('b','preview')).room.players.length,0);
    assert.equal((await call('a','invite',0,t,{to:'b'})).error,'friend');
    data['friends/b/a'] = data['friends/a/b'] = true;
    await call('a','invite',0,t,{to:'b'});
    assert.equal(data['duelInbox/b/'+id].id,id);
    await call('b','join',1);
    assert.equal((await call('b','join',0)).room.counts[0],2);
    await call('b','leave');
    assert.equal((await call('b','state')).room,null);
    for(let n=1;n<=18;n++) await call('p'+n,'join',0);
    await Promise.all([call('p19','join',0),call('p20','join',0)]);
    assert.equal((await call('p21','join',0)).error,'full');
    for(let n=0;n<20;n++) await call('q'+n,'join',1);
    assert.equal((await call('q21','join',1)).error,'full');
    assert.deepEqual((await call('a','state')).room.counts,[20,20]);
    await call('a','leave');
    assert.equal((await call('p1','state')).room,null);
});
async function live(){
    const f=fixture();
    await f.call('a','create',0);
    await f.call('b','join',1);
    await f.call('c','join',1);
    await f.call('a','start');
    f.data['studyLog/a']=[row(t,30)];
    f.data['studyLog/b']=[row(t,35)];
    f.data['studyLog/c']=[row(t,55)];
    return f;
}
test('frozen rosters, no simultaneous rooms, no client scores, cached board', async () => {
    const {call,db}=await live();
    assert.equal((await call('b','join',0)).error,'closed');
    assert.equal((await call('a','leave')).error,'closed');
    assert.equal((await call('d','join',0)).error,'closed');
    assert.equal((await teamDuel(db,'b',{act:'create',side:1,green:'g',red:'r'},t,()=> 'TF000ABCD')).error,'busy');
    const r=await call('a','state',0,t+40*min,{winner:0,reward:1e6});
    assert.equal(r.room.players.find(p=>p.me).minutes,30);
    assert.equal(r.room.reward,0);
    assert.equal(r.room.players.find(p=>p.name==='c').minutes,0);
});
test('offline automatic settlement, one fixed payout per winner despite races or lost response', async () => {
    const {db,data,call}=await live();
    const end=monthEnd(t);
    data['users/b/points']=data['leaderboard/b/points']=25;
    await dueDuels(db,end-1);
    assert.equal(data[path].phase,'live');
    await dueDuels(db,end);
    assert.equal(data[path].winner,1);
    db.fail='after';
    await Promise.allSettled([dueDuels(db,end),call('c','state',0,end),call('b','state',1,end)]);
    db.fail=null;
    await dueDuels(db,end+10*min);
    assert.equal(data[path].phase,'done');
    assert.equal(data['users/b/points'],2025);
    assert.equal(data['leaderboard/b/points'],2025);
    assert.equal(data['users/c/points'],2000);
    assert.equal(data['users/a/points'],undefined);
    assert.equal((await call('c','state',1,end+20*min)).room.reward,2000);
    assert.equal((await call('a','state',1,end+20*min)).room.reward,0);
});
test('interrupted worker retries the entire payment and ties pay nobody', async () => {
    const f=await live(),end=monthEnd(t);
    await dueDuels(f.db,end);
    f.db.fail='before';
    await assert.rejects(dueDuels(f.db,end));
    f.db.fail=null;
    await dueDuels(f.db,end+6*min);
    assert.equal(f.data['users/b/points'],2000);
    const g=await live();
    g.data['studyLog/a']=[row(t,45)];
    await dueDuels(g.db,end);
    await dueDuels(g.db,end+min);
    assert.equal(g.data[path].winner,-1);
    assert.equal(g.data[path].phase,'done');
    assert.ok(!Object.keys(g.data).some(k=>k.endsWith('/points')));
});

test('new codes use the private team collection and stay nine characters long', async () => {
    const {db, data} = fixture();
    const {room} = await teamDuel(db, 'a', {act:'create', green:'Green', red:'Red', side:0}, t);
    assert.match(room.id, /^T[A-F0-9]{8}$/);
    assert.equal(data['teamDuelRooms/'+room.id].host, 'a');
    assert.equal(Object.keys(data).some(k => k.startsWith('duelRooms/')), false);
    assert.equal((await teamDuel(db,'a',{act:'state'},t)).room.id, room.id);
    assert.equal((await teamDuel(db,'b',{act:'preview',id:'abc123'},t)).error,'code');
});

test('older invitations, seats and scheduled awards survive the switch without mixing rooms', async () => {
    const {db,data,call}=fixture();
    const oldId='D9DEAEF00', oldPath='duelRooms/'+oldId;
    data[oldPath]={id:oldId, host:'old', phase:'open', created:t, names:['A','B'],
        members:{old:{side:0,name:'old',minutes:0}}};
    data['duelSeats/old']={id:oldId,at:t};
    await call('new','create',0);
    assert.equal((await teamDuel(db,'old',{act:'state'},t)).room.id,oldId);
    assert.deepEqual((await teamDuel(db,'second',{act:'preview',id:oldId},t)).room.counts,[1,0]);
    assert.equal((await teamDuel(db,'second',{act:'join',id:oldId,side:1},t)).room.side,1);
    assert.equal((await teamDuel(db,'old',{act:'start',id:oldId},t)).room.phase,'live');
    data['studyLog/second']=[row(t,5)];
    const end=monthEnd(t);
    await dueDuels(db,end);
    await dueDuels(db,end+1);
    assert.equal(data[oldPath].phase,'done');
    assert.equal(data['users/second/points'],2000);
    assert.equal(data[path].phase,'open');
    assert.equal(data[path].host,'new');
});
