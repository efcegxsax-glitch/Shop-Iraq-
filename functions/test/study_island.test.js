'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { runIsland, studyMinutes } = require('../study_island');
const now = 1789000000000;
const session = (minutes, end = now) => ({m: minutes, e: end, s: end - minutes * 60000});
function mock(minutes = 90){
    const state = {users: {a:{points:100, other:'ok'}, b:{points:0}}, leaderboard:{a:{points:100}},
        studyLog:{a:{one:session(minutes)}}, friends:{a:{b:true}, b:{a:true}}};
    const ref = path => {
        const parts = path.split('/');
        const read = () => parts.reduce((o,k) => o?.[k],state);
        const save = v => {
            const p = parts.slice(0,-1).reduce((o,k) => (o[k] ??= {}), state);
            p[parts.at(-1)] = v;
        };
        const snap = () => {const v=structuredClone(read());return {val:()=>v};};
        return {
            child:k=>ref(path+'/'+k), async get(){return snap();},async set(v){save(v);},
            orderByKey(){return this;},limitToLast(){return this;},
            async transaction(fn){
                const v=fn(structuredClone(read()));
                if(v !== undefined)save(v);
                return {committed:v!==undefined,snapshot:snap()};
            },
        };
    };
    return {ref,state};
}
test('Study time deduplicates overlapping minutes and ignores future sessions',()=>{
    assert.equal(studyMinutes({a:session(60),b:session(30),c:session(10,now+900000)},now),60);
});
test('Only eligible next level can be built, and progress survives log rotation',async()=>{
    const db=mock(35);
    const build=level=>runIsland(db,'a',{action:'build',level},now);
    assert.equal((await build(2)).level,0);
    assert.equal((await build(1)).level,1);
    assert.equal((await build(2)).level,1);
    db.state.studyLog.a={};
    assert.equal((await build(2)).minutes,35);
});
test('Concurrent repeat and lost acknowledgement debit only once',async()=>{
    const db=mock(),buy=()=>runIsland(db,'a',{action:'buy',item:'palm',price:20});
    await Promise.all([buy(),buy()]);
    assert.equal(db.state.users.a.points,80);
    assert.equal(db.state.users.a.other,'ok');
    assert.equal(db.state.leaderboard.a.points,80);
    delete db.state.studyIslands.a.owned;
    const s=await buy();
    assert.equal(s.points,80);
    assert.deepEqual(s.placed,['palm']);
    assert.ok(!s.pending);
    assert.deepEqual((await runIsland(db,'a',{action:'place',item:'palm',show:false})).placed,[]);
    assert.deepEqual((await buy()).owned,['palm']);
});
test('Wrong price, unaffordable purchase and unowned furniture are rejected',async()=>{
    const db=mock();
    for (const item of ['palm','__proto__','x/y']) {
        await assert.rejects(runIsland(db,'a',{action:'buy',item,price:-1}),/price/);
    }
    await assert.rejects(runIsland(db,'b',{action:'buy',item:'desk',price:35}),/balance/);
    await assert.rejects(runIsland(db,'a',{action:'place',item:'desk',show:true}),/item/);
    assert.equal(db.state.users.b.points,0);
    assert.equal(db.state.users.a.points,100);
});
test('A visitor needs consent, mutual friendship and no blocks, and sees no wallet or hours',async()=>{
    const db=mock(),visit=()=>runIsland(db,'b',{action:'visit',friend:'a'});
    await assert.rejects(visit(),/private/);
    await runIsland(db,'a',{action:'share',allow:true});
    assert.deepEqual(await visit(),{level:0,placed:[]});
    db.state.blockedUsers={a:{b:true}};
    await assert.rejects(visit(),/private/);
    db.state.blockedUsers={b:{a:true}};
    await assert.rejects(visit(),/private/);
    db.state.blockedUsers={};delete db.state.friends.a.b;
    await assert.rejects(visit(),/private/);
    await assert.rejects(runIsland(db,'b',{action:'visit',friend:'x/y'}),/friend/);
});

test('Reopening after the debit but before delivery recovers item and rank', async () => {
    const db = mock();
    const original = db.ref;
    let lost = true;
    db.ref = path => {
        const r = original(path);
        if (path === 'studyIslands/a' && lost) {
            r.child = () => ({async set() { lost = false; throw Error('offline'); }});
        }
        return r;
    };
    const buy = () => runIsland(db, 'a', {action:'buy', item:'cherry', price:45});
    await assert.rejects(buy(), /offline/);
    assert.equal(db.state.users.a.points, 55);
    assert.equal(db.state.leaderboard.a.points, 100);
    const s = await buy();
    assert.equal(s.points, 55);
    assert.equal(db.state.leaderboard.a.points, 55);
    assert.deepEqual(s.placed, ['cherry']);
});
