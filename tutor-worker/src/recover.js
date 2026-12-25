// استرجاع الحساب: the panel gives a student back an account they lost (see admin.html, stRecover). Only the panel's
// account may ask (index.js checks ADMIN_EMAIL). Two ways:
//   - 'email': the sign-in email becomes one the student owns now (confirmed, since the admin checked who they are),
//     and the copies of it (users/{uid}/email, phoneIndex/{pk}.e) follow, so phone sign-in keeps working;
//   - 'pass': a new temporary password, returned once to the panel and stored nowhere; the student changes it later.
// Every recovery goes in auditLog (who, which student, which way), never the password itself.
export const EMAIL_RE = /^[^\s@]{1,64}@[^\s@]{1,80}\.[a-z]{2,24}$/i;
const UID_RE = /^[A-Za-z0-9]{20,40}$/;
const PK_RE = /^[0-9]{7,20}$/;
// no 0/O, 1/l/I: read out over the phone without mistakes
const ALPHA = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';

export function tempPassword(rand = (n) => crypto.getRandomValues(new Uint8Array(n))) {
    const b = rand(40);
    let s = '';
    for (const x of b) {
        if (x >= 216) continue;            // 216 = 4 * 54: no bias
        s += ALPHA[x % ALPHA.length];
        if (s.length === 10) break;
    }
    // at least one digit, so weak-password checks never refuse it
    return s.length === 10 && /[0-9]/.test(s) ? s : tempPassword(rand);
}

// -> { ok: true, email } | { ok: true, pass } | { error }
export async function recoverAccount({ db, auth, admin, target, way, email, pk, now, rand }) {
    if (!UID_RE.test(String(target || ''))) return { error: 'bad' };
    const acc = await auth.lookup(target);
    if (!acc) return { error: 'not_found' };
    const user = (await db.get('users/' + target)) || {};
    const log = (extra) => ({
        ['auditLog/' + now.toString(36) + Math.random().toString(36).slice(2, 6)]: {
            at: now, by: { t: 'panel', e: String(admin || '').slice(0, 60) }, k: 'recover', uid: target,
            num: String(user.studentNumber || ''), name: String(user.fullName || '').slice(0, 80), ...extra,
        },
    });
    if (way === 'email') {
        const e = String(email || '').trim().toLowerCase();
        if (!EMAIL_RE.test(e) || e.length > 100) return { error: 'bad_email' };
        if (admin && e === String(admin).toLowerCase()) return { error: 'bad_email' };
        const old = String(acc.email || '');
        if (e === old.toLowerCase()) return { error: 'same' };
        const r = await auth.update(target, { email: e, emailVerified: true });
        if (r.error) return { error: /EMAIL_EXISTS/.test(r.error) ? 'taken' : 'auth' };
        const up = { ['users/' + target + '/email']: e, ...log({ way: 'email', ch: { email: [old, e] } }) };
        if (PK_RE.test(String(pk || ''))) {
            const rec = await db.get('phoneIndex/' + pk);
            if (rec && rec.u === target) up['phoneIndex/' + pk + '/e'] = e;
        }
        await db.update(up);
        return { ok: true, email: e };
    }
    if (way === 'pass') {
        if (!acc.email) return { error: 'no_email' };
        const pass = tempPassword(rand);
        const r = await auth.update(target, { password: pass });
        if (r.error) return { error: 'auth' };
        await db.update(log({ way: 'pass' }));
        return { ok: true, pass, email: acc.email };
    }
    return { error: 'bad' };
}
