// Only the isolated local Realtime Database emulator is used.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {initializeTestEnvironment,assertFails,assertSucceeds} from '@firebase/rules-unit-testing';
import {get,ref,set,update,serverTimestamp} from 'firebase/database';

import {withShopPremium} from './shop-premium-rules.mjs';
const rules = withShopPremium(readFileSync(new URL('../database.rules.json',import.meta.url),'utf8'));
assert.equal(withShopPremium(rules),rules);
const env=await initializeTestEnvironment({
    projectId:'demo-isp',
    database:{host:'127.0.0.1',port:9000,rules},
});
const user = env.authenticatedContext('student').database();
const admin = env.authenticatedContext('staff').database();
const anon = env.unauthenticatedContext().database();
const price=5000;
async function prepare(membership) {
    await env.withSecurityRulesDisabled(async ctx => {
        await set(ref(ctx.database()),{
            admins:{staff:true},
            users:{student:{points:8000}},leaderboard:{student:{points:8000}},
            shop:{rate:10,items:{book:{n:'دفتر',cat:'books',img:'cover',pd:500}}},
            premium:{student:membership},
        });
    });
}
function order(id,pay='points',subtract=true) {
    const o={u:'student',name:'طالب',phone:'07700000000',gov:'بغداد',addr:'عنوان تجريبي',
        pay,st:'new',at:serverTimestamp(),rate:10,totalD:500,totalP:price,
        items:{book:{n:'دفتر',q:1,pd:500,pp:price}}};
    const writes={['shopOrders/'+id]:o,['shopMine/student/'+id]:true};
    if(pay==='points' && subtract) Object.assign(writes,{
        'users/student/points':8000-price,'leaderboard/student/points':8000-price,
        'users/student/ps':'s:'+id,
    });
    return writes;
}
const points = async () => (await get(ref(user,'users/student/points'))).val();
try {
    const now=Date.now();
    for (const prem of [null,{at:1,until:now-5000},{until:'invalid',at:1}]) {
        await prepare(prem);
        await assertFails(update(ref(user),order('blocked')));
        assert.equal(await points(),8000);
        assert.equal((await get(ref(user,'shopMine/student'))).exists(),false);
        await assertSucceeds(update(ref(user),order('delivery','cash')));
        assert.equal(await points(),8000);
    }
    for(const prem of [{at:1,until:now+3600000},{at:1}]) {
        await prepare(prem);
        await assertFails(update(ref(user),order('free','points',false)));
        await assertSucceeds(update(ref(user),order('purchase')));
        assert.equal(await points(),3000);
        assert.equal((await get(ref(user,'shopOrders/purchase/pay'))).val(),'points');
        await assertFails(update(ref(user),order('purchase')));
        await assertSucceeds(update(ref(user),order('cash2','cash')));
        assert.equal(await points(),3000);
        await env.withSecurityRulesDisabled(ctx=>set(ref(ctx.database(),'premium/student'),null));
        await assertSucceeds(set(ref(admin,'shopOrders/purchase/st'),'prep'));
        await assertSucceeds(set(ref(admin,'shop/library/book'),false));
        await assertFails(set(ref(user,'shop/library/book'),true));
        await assertSucceeds(set(ref(admin,'shop/library/book'),null));
    }
    await assertFails(update(ref(anon),order('visitor','cash')));
    console.log('Shop membership, debit, cash, order history, admin fulfillment and listing checks passed.');
} finally {
    await env.cleanup();
}
