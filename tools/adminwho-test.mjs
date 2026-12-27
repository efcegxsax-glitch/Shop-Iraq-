// The panel's sign-in lookup and switch (tutor-worker/src/adminwho.js) with a fake auth and database.
import { accountInfo, setSignIn } from '../tutor-worker/src/adminwho.js';
let pass = 0, fail = 0;
const ok = (c, m) => { if (c) pass++; else { fail++; console.log('FAIL', m); } };
const U = 'qQ3V39t861OI3TQ093XrMM9vwK02';
const calls = [], writes = [];
const auth = {
    async lookup(uid) { return uid === U ? { email: 'x@y.iq', providers: ['password'], disabled: false } : null; },
    async update(uid, f) { calls.push([uid, f]); return {}; },
};
const db = { async get() { return null; }, async update(u) { writes.push(u); } };
ok((await accountInfo({ auth, target: 'bad id' })).error === 'bad', 'bad id');
ok((await accountInfo({ auth, target: 'A'.repeat(28) })).error === 'not_found', 'unknown');
const r = await accountInfo({ auth, target: U });
ok(r.ok && r.acc.email === 'x@y.iq', 'found');
const s = await setSignIn({ db, auth, admin: 'adm@x.iq', target: U, off: true, now: 1000 });
ok(s.ok && s.off === true, 'off');
ok(calls[0][1].disableUser === true, 'disableUser sent');
const log = Object.values(writes[0])[0];
ok(log.k === 'signinOff' && log.uid === U && log.name === 'x@y.iq', 'audit');
await setSignIn({ db, auth, admin: 'adm@x.iq', target: U, off: false, now: 2000 });
ok(calls[1][1].disableUser === false && Object.values(writes[1])[0].k === 'signinOn', 'on again');
ok((await setSignIn({ db, auth: { ...auth, update: async () => ({ error: 'USER_NOT_FOUND' }) }, target: U, off: true, now: 1 })).error === 'USER_NOT_FOUND', 'error passes');
console.log('passed', pass, 'failed', fail);
if (fail) process.exit(1);
