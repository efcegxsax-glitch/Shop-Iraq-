// node --test tutor-worker/test : استرجاع الحساب with a fake database and sign-in system
import test from 'node:test';
import assert from 'node:assert/strict';
import { recoverAccount, tempPassword } from '../src/recover.js';

const U = 'abcdefghij0123456789AB';
function fakes({ email = 'old@x.com', taken = false, phone = { u: U, e: 'old@x.com' } } = {}) {
    const data = { ['users/' + U]: { studentNumber: '42', fullName: 'علي', email }, 'phoneIndex/07701234567': phone };
    const calls = [];
    return {
        calls, data,
        db: { get: async (p) => data[p] ?? null, update: async (up) => { Object.assign(data, up); } },
        auth: {
            lookup: async (uid) => (uid === U ? { email } : null),
            update: async (uid, f) => { calls.push(f); return taken && f.email ? { error: 'EMAIL_EXISTS' } : {}; },
        },
    };
}
const base = (f, o) => recoverAccount({ db: f.db, auth: f.auth, admin: 'panel.admin@x.app', target: U, now: 1700000000000, ...o });

test('a new email: confirmed, copied to the record and the phone index, logged', async () => {
    const f = fakes();
    const r = await base(f, { way: 'email', email: ' New@Gmail.com ', pk: '07701234567' });
    assert.deepEqual(r, { ok: true, email: 'new@gmail.com' });
    assert.deepEqual(f.calls, [{ email: 'new@gmail.com', emailVerified: true }]);
    assert.equal(f.data['users/' + U + '/email'], 'new@gmail.com');
    assert.equal(f.data['phoneIndex/07701234567/e'], 'new@gmail.com');
    const log = Object.entries(f.data).find(([k]) => k.startsWith('auditLog/'))[1];
    assert.equal(log.k, 'recover'); assert.equal(log.way, 'email'); assert.deepEqual(log.ch.email, ['old@x.com', 'new@gmail.com']);
});

test('the phone index of someone else is left alone', async () => {
    const f = fakes({ phone: { u: 'someoneElse000000000000', e: 'z@z.com' } });
    await base(f, { way: 'email', email: 'n@n.com', pk: '07701234567' });
    assert.equal(f.data['phoneIndex/07701234567/e'], undefined);
});

test('refused: bad, the same, the panel\'s own, an email already used', async () => {
    assert.equal((await base(fakes(), { way: 'email', email: 'nope' })).error, 'bad_email');
    assert.equal((await base(fakes(), { way: 'email', email: 'OLD@x.com' })).error, 'same');
    assert.equal((await base(fakes(), { way: 'email', email: 'panel.admin@x.app' })).error, 'bad_email');
    assert.equal((await base(fakes({ taken: true }), { way: 'email', email: 'a@b.com' })).error, 'taken');
    assert.equal((await base(fakes(), { target: 'bad', way: 'pass' })).error, 'bad');
    assert.equal((await base(fakes(), { target: 'zzzzzzzzzzzzzzzzzzzzzz', way: 'pass' })).error, 'not_found');
    assert.equal((await base(fakes(), { way: 'other' })).error, 'bad');
});

test('a temporary password: returned once, never in the log', async () => {
    const f = fakes();
    const r = await base(f, { way: 'pass' });
    assert.equal(r.ok, true); assert.match(r.pass, /^[a-zA-Z2-9]{10}$/); assert.match(r.pass, /[0-9]/);
    assert.deepEqual(f.calls, [{ password: r.pass }]);
    assert.ok(!JSON.stringify(f.data).includes(r.pass));
    assert.equal((await base(fakes({ email: '' }), { way: 'pass' })).error, 'no_email');
});

test('temporary passwords differ and avoid look-alike letters', () => {
    const s = new Set(Array.from({ length: 200 }, () => tempPassword()));
    assert.equal(s.size, 200);
    for (const p of s) assert.doesNotMatch(p, /[0O1lI]/);
});
