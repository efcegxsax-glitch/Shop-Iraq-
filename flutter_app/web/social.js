// Sign in with Google, Apple or Facebook through Firebase's own pop-up (the
// same Firebase project as the website). The app keeps its session with the
// REST tokens, so this only hands the tokens over and forgets the user here.
import { initializeApp } from './fb/firebase-app.js';
import {
  initializeAuth, inMemoryPersistence, browserPopupRedirectResolver,
  signInWithPopup, signOut, GoogleAuthProvider, FacebookAuthProvider, OAuthProvider,
} from './fb/firebase-auth.js';

let auth = null;
try {
  const app = initializeApp({
    apiKey: 'AIzaSyBTb8xXZka320h1vS9Przl4ygzHXwesUWI',
    authDomain: 'iraqi-student-platform-9918d.firebaseapp.com',
    projectId: 'iraqi-student-platform-9918d',
    appId: '1:16734952715:web:6c11e771fb86f9d185960e',
  }, 'akadmy');
  auth = initializeAuth(app, {
    persistence: inMemoryPersistence,
    popupRedirectResolver: browserPopupRedirectResolver,
  });
  auth.languageCode = 'ar';
} catch (e) { auth = null; }

window.akSocial = async (id) => {
  if (!auth) return JSON.stringify({ ok: false, code: 'ak/no-auth' });
  try {
    let p;
    if (id === 'google.com') {
      p = new GoogleAuthProvider();
      p.setCustomParameters({ prompt: 'select_account' });
    } else if (id === 'facebook.com') {
      p = new FacebookAuthProvider();
      p.addScope('email');
    } else {
      p = new OAuthProvider('apple.com');
      p.addScope('email');
      p.addScope('name');
      p.setCustomParameters({ locale: 'ar' });
    }
    const run = signInWithPopup(auth, p, browserPopupRedirectResolver);
    // a window that never answers must not leave the app waiting for ever
    const r = await Promise.race([run, new Promise((_, rej) => setTimeout(() => rej({ code: 'ak/timeout' }), 120000))]);
    const u = r.user;
    const t = await u.getIdTokenResult();
    const out = {
      ok: true, uid: u.uid, idToken: t.token, refreshToken: u.refreshToken,
      exp: Date.parse(t.expirationTime) || 0, email: u.email || '',
      name: u.displayName || '', photo: u.photoURL || '',
    };
    signOut(auth).catch(() => {});
    return JSON.stringify(out);
  } catch (e) {
    return JSON.stringify({ ok: false, code: String((e && e.code) || ''), msg: String((e && e.message) || '').slice(0, 200) });
  }
};
