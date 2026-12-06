// Google sign-in for the iPhone app added to the home screen (see tutor-worker/src/ghand.js).
// In that app Apple lets no Google pop-up come back, so:
//   the home-screen app opens the website in Safari with a one-time code (?gh=<code>) and waits (_ghWait);
//   in Safari the page shows one Google button (ghShow); after the usual Google pop-up it gives Google's ID token
//   to the server under the code and says "go back to the app";
//   the home-screen app picks the token up and signs in with it, as if the pop-up had worked there.
// Loaded on demand by app._need('ghand').
(function () {
    const G = '<svg viewBox="0 0 48 48" width="24" height="24" aria-hidden="true"><path fill="#EA4335" d="M24 9.5c3.5 0 6.6 1.2 9.1 3.6l6.8-6.8C35.8 2.4 30.3 0 24 0 14.6 0 6.5 5.4 2.6 13.3l7.9 6.1C12.4 13.6 17.7 9.5 24 9.5z"/><path fill="#4285F4" d="M46.5 24.5c0-1.6-.1-3.1-.4-4.5H24v8.5h12.7c-.6 3-2.3 5.5-4.8 7.2l7.6 5.9c4.4-4.1 7-10.1 7-17.1z"/><path fill="#FBBC05" d="M10.5 28.6c-.5-1.5-.8-3-.8-4.6s.3-3.1.8-4.6l-7.9-6.1C.9 16.5 0 20.1 0 24s.9 7.5 2.6 10.7l7.9-6.1z"/><path fill="#34A853" d="M24 48c6.5 0 11.9-2.1 15.9-5.8l-7.6-5.9c-2.1 1.4-4.9 2.3-8.3 2.3-6.3 0-11.6-4.1-13.5-9.9l-7.9 6.1C6.5 42.6 14.6 48 24 48z"/></svg>';
    const CSS = `
.gh-w { position: fixed; inset: 0; z-index: 130; display: flex; align-items: center; justify-content: center; padding: 20px; background: rgba(2, 6, 23, .55); }
.gh-c { width: 100%; max-width: 380px; padding: 26px 20px 20px; border-radius: 24px; text-align: center; color: var(--text); background: linear-gradient(var(--surface), var(--surface)), var(--bg, #fff); box-shadow: 0 30px 60px -20px rgba(0, 0, 0, .5); box-sizing: border-box; }
.gh-c img.ic { display: block; width: 70px; height: 70px; border-radius: 18px; margin: 0 auto 10px; }
.gh-c h3 { margin: 0 0 6px; font-size: 19px; font-weight: 900; line-height: 1.5; }
.gh-c p { margin: 0 0 16px; font-size: 13.5px; line-height: 1.8; color: var(--text2); }
.gh-g { display: flex; align-items: center; justify-content: center; gap: 10px; width: 100%; height: 54px; border-radius: 15px; border: 1.5px solid var(--border); background: #fff; color: #1F1F1F; font: inherit; font-size: 16px; font-weight: 800; }
.gh-g:disabled { opacity: .6; }
.gh-x { margin-top: 10px; padding: 8px 14px; border: 0; background: none; font: inherit; font-size: 14px; font-weight: 800; color: var(--text2); }
.gh-spin { width: 46px; height: 46px; margin: 4px auto 14px; border-radius: 50%; border: 4px solid rgba(66, 133, 244, .2); border-top-color: #4285F4; animation: iniSpin .9s linear infinite; }
@keyframes iniSpin { to { transform: rotate(360deg); } }
.gh-ok { width: 74px; height: 74px; margin: 2px auto 12px; border-radius: 50%; display: grid; place-items: center; color: #fff; background: #10B981; font-size: 38px; font-weight: 900; }
.gh-err { margin: 10px 0 0; font-size: 13px; font-weight: 700; color: #DC2626; }
`;
    const css = () => { if (!document.getElementById('ghCss')) { const s = document.createElement('style'); s.id = 'ghCss'; s.textContent = CSS; document.head.appendChild(s); } };
    const post = async (body) => {
        const r = await fetch(app._tutorUrl(), { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
        return { s: r.status, j: await r.json().catch(() => ({})) };
    };

    Object.assign(app, {
        // ---- in the home-screen app: wait for the token from Safari, then sign in with it
        // via: the server page that opens Safari, offered if Safari did not open by itself
        _ghWait(code, reauthUser, via) {
            css();
            document.getElementById('ghWait')?.remove();
            const el = document.createElement('div');
            el.id = 'ghWait'; el.className = 'gh-w';
            el.innerHTML = `<div class="gh-c"><div class="gh-spin"></div><h3>كمّل الدخول بـ Google</h3>
                <p>ينفتح Safari هسه. اضغط "المتابعة بحساب Google" هناك واختار حسابك، وبعدها ارجع هنا، الدخول يكمل وحده.</p>
                ${via ? `<a class="gh-g" id="ghOpen" href="${via}" target="_blank" rel="noopener" style="text-decoration:none">ما انفتح Safari؟ اضغط هنا</a>` : ''}
                <button class="gh-x" id="ghCancel">إلغاء</button></div>`;
            document.body.appendChild(el);
            return new Promise((resolve, reject) => {
                let done = false, timer = 0;
                const end = () => { done = true; clearTimeout(timer); document.removeEventListener('visibilitychange', onVis); el.remove(); };
                const start = Date.now();
                const poll = async () => {
                    if (done) return;
                    clearTimeout(timer);
                    if (Date.now() - start > 8 * 60000) { end(); reject({ code: 'isp/popup-timeout' }); return; }
                    let r = null;
                    try { r = await post({ mode: 'ghget', code }); } catch (e) {}
                    if (done) return;
                    if (r && r.j && r.j.t) {
                        end();
                        const h = window.firebaseAuthHelpers, cred = h.GoogleAuthProvider.credential(r.j.t);
                        (reauthUser ? h.reauthenticateWithCredential(reauthUser, cred) : h.signInWithCredential(window.firebaseAuth, cred)).then(resolve, reject);
                        return;
                    }
                    if (r && r.j && r.j.gone) { end(); reject({ code: 'isp/popup-timeout' }); return; }
                    timer = setTimeout(poll, document.hidden ? 8000 : 5000);
                };
                const onVis = () => { if (!document.hidden) poll(); };
                document.addEventListener('visibilitychange', onVis);
                el.querySelector('#ghCancel').onclick = () => { end(); reject({ code: 'auth/user-cancelled' }); };
                timer = setTimeout(poll, 4000);
            });
        },

        // ---- in Safari, opened from the home-screen app with ?gh=<code>
        ghShow(code) {
            css();
            document.getElementById('ghPage')?.remove();
            const el = document.createElement('div');
            el.id = 'ghPage'; el.className = 'gh-w'; el.style.background = 'var(--bg, #F1F5F3)';
            el.innerHTML = `<div class="gh-c"><img class="ic" src="icons/icon-192.png" alt=""><h3>الدخول بحساب Google</h3>
                <p>اضغط الزر واختار حسابك، وبعدها ارجع لتطبيق أكـادمي السادس.</p>
                <button class="gh-g" id="ghGo">${G}المتابعة بحساب Google</button><p class="gh-err" id="ghErr" style="display:none"></p></div>`;
            document.body.appendChild(el);
            el.querySelector('#ghGo').onclick = () => this._ghGo(code);
        },
        _ghGo(code) {
            const h = window.firebaseAuthHelpers, auth = window.firebaseAuth, btn = document.getElementById('ghGo'), err = document.getElementById('ghErr');
            if (!h || !auth) return;
            const had = auth.currentUser ? auth.currentUser.uid : '';
            const provider = new h.GoogleAuthProvider();
            provider.setCustomParameters({ prompt: 'select_account' });
            this._authFlowInProgress = true;
            if (btn) btn.disabled = true;
            if (err) err.style.display = 'none';
            // the pop-up is opened right here, inside the tap
            h.signInWithPopup(auth, provider, h.browserPopupRedirectResolver).then(async (res) => {
                const c = h.GoogleAuthProvider.credentialFromResult(res), tok = c && c.idToken;
                if (!tok) throw { code: 'isp/no-token' };
                const r = await post({ mode: 'ghput', code, t: tok });
                if (!(r.j && r.j.ok)) throw { code: 'isp/hand-' + (r.j && r.j.error || r.s) };
                // this Safari page was only the door: leave it as it was
                if (!had || had !== res.user.uid) { try { await h.signOut(auth); } catch (e) {} }
                const c2 = document.querySelector('#ghPage .gh-c');
                if (c2) c2.innerHTML = '<div class="gh-ok">✓</div><h3>تم! ارجع للتطبيق</h3><p>سكّر هاي الصفحة وارجع لتطبيق أكـادمي السادس على شاشتك، الدخول يكمل وحده.</p>';
                setTimeout(() => { try { window.close(); } catch (e) {} }, 1500);
            }).catch((e) => {
                const code2 = (e && e.code) || '';
                if (btn) btn.disabled = false;
                if (code2 === 'auth/popup-closed-by-user' || code2 === 'auth/cancelled-popup-request') return;
                if (err) { err.style.display = ''; err.textContent = code2 === 'auth/popup-blocked' ? 'Safari منع نافذة Google. اضغط الزر مرة ثانية.' : 'ما كمل الدخول (' + (code2 || 'خطأ') + '). حاول مرة ثانية.'; }
            }).finally(() => { this._authFlowInProgress = false; });
        },
    });
})();
