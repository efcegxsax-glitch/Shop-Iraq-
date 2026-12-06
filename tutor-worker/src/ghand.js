// Google sign-in for the iPhone app added to the home screen. Apple gives that app no working Google pop-up, so the app
// opens the website in Safari with a one-time code (?gh=<code>); there the student signs in with Google's pop-up as usual,
// and the page hands the Google ID token to this Worker under the code (mode ghput). The home-screen app asks for it
// (mode ghget) and signs in with it (Firebase checks the token itself). A token waits at most 10 minutes, is handed out
// once and is then deleted. The code is random and known only to that app, so nobody else can pick the token up.
export const HAND_RE = /^[A-Za-z0-9]{24,40}$/;
export const JWT_RE = /^[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}$/;
const LIFE = 10 * 60000;

export async function handPut(db, code, token, now) {
    if (!HAND_RE.test(String(code || '')) || typeof token !== 'string' || token.length > 4096 || !JWT_RE.test(token)) return { error: 'bad' };
    if (await db.get('gHand/' + code)) return { error: 'used' };
    await db.put('gHand/' + code, { t: token, at: now });
    return { ok: true };
}

export async function handGet(db, code, now) {
    if (!HAND_RE.test(String(code || ''))) return { error: 'bad' };
    const v = await db.get('gHand/' + code);
    if (!v) return { wait: true };
    await db.del('gHand/' + code);
    if (!(Number(v.at) > now - LIFE) || typeof v.t !== 'string') return { gone: true };
    return { t: v.t };
}
