// What bio3d.html and phys3d.html share: the website's look (css/app.css, lucide icons, the Tajawal-like font), a tiny
// stand-in for the website's `app` object, and the talk with the Flutter app (same messages as g3d_room.html):
//   out: {t:'title', a, b} (the page's title and line under it), {t:'close'} (back from the first screen)
//   in:  {t:'back'} (the app's back button)
// The 3D code itself is the website's own (js/bio/*, js/phys/*, js/phys.js), loaded from the site, so both stay one.
(function () {
    const q = new URLSearchParams(location.search);
    const base = q.get('b') || (location.hostname.endsWith('github.io') ? 'https://efcegxsax-glitch.github.io/Shop-Iraq-/' : '/Shop-Iraq-/');
    const BASE = new URL(base, location.href).href;
    window.X3D_BASE = BASE;
    window.escapeHtml = (v) => String(v == null ? '' : v).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
    window.jsArg = (v) => window.escapeHtml(JSON.stringify(v == null ? '' : String(v)));
    window.lucide = window.lucide || { createIcons() {} };
    window.APP_VER = q.get('v') || '1';
    const out = (m) => {
        const s = JSON.stringify(m);
        try { if (window.G3D && window.G3D.postMessage) window.G3D.postMessage(s); } catch (e) {}
        try { if (window.parent !== window) window.parent.postMessage({ g3d: s }, '*'); } catch (e) {}
    };
    window.x3dOut = out;
    window.app = {
        currentView: '',
        switchView(v) { this.currentView = v; },
        goBack() { out({ t: 'close' }); },
        showToast(t) {
            let el = document.getElementById('x3dToast');
            if (!el) { el = document.createElement('div'); el.id = 'x3dToast'; document.body.appendChild(el); }
            el.textContent = t; el.className = 'on'; clearTimeout(el._t); el._t = setTimeout(() => { el.className = ''; }, 2600);
        },
    };
    // the title line follows the page's own title elements
    window.x3dWatchTitle = (tid, sid) => {
        const t = document.getElementById(tid), s = document.getElementById(sid);
        let last = '';
        const send = () => { const k = (t.textContent || '') + '|' + (s.textContent || ''); if (k !== last) { last = k; out({ t: 'title', a: t.textContent || '', b: s.textContent || '' }); } };
        new MutationObserver(send).observe(t, { childList: true, characterData: true, subtree: true });
        new MutationObserver(send).observe(s, { childList: true, characterData: true, subtree: true });
        send();
    };
    window.x3dOnBack = (fn) => {
        const run = (s) => { try { const m = JSON.parse(s); if (m && m.t === 'back') fn(); } catch (e) {} };
        window.g3d = run;
        window.addEventListener('message', (e) => { if (e.source === window.parent && e.data && typeof e.data.g3dIn === 'string') run(e.data.g3dIn); });
    };
    const css = document.createElement('link');
    css.rel = 'stylesheet'; css.href = BASE + 'css/app.css?v=' + window.APP_VER;
    document.head.appendChild(css);
    window.x3dScript = (src) => new Promise((ok, no) => { const s = document.createElement('script'); s.src = BASE + src; s.onload = ok; s.onerror = no; document.head.appendChild(s); });
    window.x3dIcons = window.x3dScript('js/vendor/lucide.min.js').catch(() => {});
    if (matchMedia('(prefers-color-scheme: dark)').matches && q.get('dark') === '1') document.documentElement.classList.add('dark');
})();
