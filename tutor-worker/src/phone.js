// Signing in with a phone number needs the email that belongs to it. That lookup used to be a public read of
// phoneIndex/{number} in the database (anyone who knew a number could read the email). Now it goes through the
// Worker: one number per request, a strict rate limit per caller, and the same answer shape whether the number
// exists or not.
export const PHONE_RE = /^[0-9]{7,20}$/;
const EMAIL_RE = /^[^\s@<>"']+@[^\s@<>"']+\.[^\s@<>"']+$/;

// db = the Worker's database access ({ get(path) }). Returns the email, or '' when there is none.
export async function phoneEmail(db, pk) {
    if (typeof pk !== 'string' || !PHONE_RE.test(pk)) return '';
    const rec = await db.get('phoneIndex/' + pk);
    const e = rec && typeof rec.e === 'string' ? rec.e : '';
    return e.length <= 120 && EMAIL_RE.test(e) ? e : '';
}

// Accounts made with email + password from this moment must confirm their email (the app's EV_FROM). A number held by
// such an account that was never confirmed (or by an account that no longer exists) is free again after 2 minutes:
// the student mistyped the email or gave a made-up one and is now making a real account with their own number.
export const EV_FROM = Date.UTC(2026, 11, 7, 12, 0, 0);
export const STALE_MS = 2 * 60000;
export function holderStale(acc, now) {
    if (!acc) return true;
    if (acc.emailVerified || (acc.providers || []).some((p) => p !== 'password')) return false;
    return acc.createdAt >= EV_FROM && now - acc.createdAt > STALE_MS;
}
// -> { e, free }: the email for signing in, and whether a new account may take this number
export async function phoneInfo(db, auth, pk, now) {
    if (typeof pk !== 'string' || !PHONE_RE.test(pk)) return { e: '', free: false };
    const rec = await db.get('phoneIndex/' + pk);
    const e = rec && typeof rec.e === 'string' && rec.e.length <= 120 && EMAIL_RE.test(rec.e) ? rec.e : '';
    if (!rec || !rec.u || !auth || !auth.ok) return { e, free: false };
    try { return { e, free: holderStale(await auth.lookup(rec.u), now) }; } catch (err) { console.error('phone holder lookup', err && err.message); return { e, free: false, ck: 0 }; }
}
// a signed-in student with a confirmed email takes their own number (the one on their record) back from a stale holder
export async function phoneClaim(db, auth, uid, email, pk, now) {
    if (typeof pk !== 'string' || !PHONE_RE.test(pk) || !uid || !email) return { ok: false, why: 'bad' };
    const mine = String((await db.get('users/' + uid + '/phone')) || '').replace(/[^0-9]/g, '');
    if (mine !== pk) return { ok: false, why: 'not_mine' };
    const rec = await db.get('phoneIndex/' + pk);
    if (rec && rec.u && rec.u !== uid) {
        let acc;
        try { acc = await auth.lookup(rec.u); } catch { return { ok: false, why: 'cant_check' }; }
        if (!holderStale(acc, now)) return { ok: false, why: 'taken' };
    }
    if (!rec || rec.u !== uid || rec.e !== email) await db.put('phoneIndex/' + pk, { e: email, u: uid });
    return { ok: true };
}
