// ملف الطالب: what the sign-in system knows about an account (its email, how it signs in, when it was made and last
// used), for an account whose record says little (no name, no email), and turning its sign-in off or on. Only the
// panel's account may ask (index.js checks ADMIN_EMAIL). Turning sign-in off goes in auditLog.
const UID_RE = /^[A-Za-z0-9]{20,40}$/;

// -> { ok, acc } | { error }
export async function accountInfo({ auth, target }) {
    if (!UID_RE.test(String(target || ''))) return { error: 'bad' };
    const acc = await auth.lookup(target);
    if (!acc) return { error: 'not_found' };
    return { ok: true, acc };
}

// -> { ok, off } | { error }
export async function setSignIn({ db, auth, admin, target, off, now }) {
    if (!UID_RE.test(String(target || ''))) return { error: 'bad' };
    const acc = await auth.lookup(target);
    if (!acc) return { error: 'not_found' };
    const r = await auth.update(target, { disableUser: !!off });
    if (r.error) return { error: r.error };
    const user = (await db.get('users/' + target)) || {};
    await db.update({
        ['auditLog/' + now.toString(36) + Math.random().toString(36).slice(2, 6)]: {
            at: now, by: { t: 'panel', e: String(admin || '').slice(0, 60) }, k: off ? 'signinOff' : 'signinOn', uid: target,
            num: String(user.studentNumber || ''), name: String(user.fullName || acc.email || '').slice(0, 80),
        },
    });
    return { ok: true, off: !!off };
}
