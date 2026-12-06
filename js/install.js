// "Install the app" popup for the website (never inside the installed app or the Android/iPhone app).
// A new visitor sees it a few seconds after the page opens; "بعدين" shows it again after 3 days, at most 3 times.
// What it says depends on the phone and browser:
//   Android Chrome / Edge / Samsung: the browser's own install dialog, from one button (when the browser offers it),
//     else the steps from the ⋮ menu;
//   iPhone Safari / Chrome: the steps (Share, then "Add to Home Screen"), since iPhones have no install dialog;
//   inside Instagram / TikTok / Facebook / Snapchat: these cannot install, so "open it in the browser" first
//     (on Android one button opens it in Chrome), with a "copy the link" button.
// Loaded on demand by app._need('install').
(function () {
    const KEY = 'isp_inst_pop';
    const ua = navigator.userAgent || '';
    const isIOS = /iPhone|iPad|iPod/i.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
    const isAndroid = /Android/i.test(ua);
    const inApp = /Instagram|FBAN|FBAV|FB_IAB|FBIOS|musical_ly|Bytedance|TikTok|trill|Snapchat|Line\/|; wv\)/i.test(ua);
    const appName = /Instagram/i.test(ua) ? 'انستكرام' : /musical_ly|Bytedance|TikTok|trill/i.test(ua) ? 'تيك توك' : /FBAN|FBAV|FB_IAB|FBIOS/i.test(ua) ? 'فيسبوك' : /Snapchat/i.test(ua) ? 'سناب شات' : 'تطبيق ثاني';
    const iosChrome = isIOS && /CriOS|EdgiOS|FxiOS|OPiOS/i.test(ua);
    const firefox = /Firefox/i.test(ua) && !isIOS;

    const SVG = {
        share: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 15V3"/><path d="m8 7 4-4 4 4"/><path d="M7 10H6a2 2 0 0 0-2 2v7a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-7a2 2 0 0 0-2-2h-1"/></svg>',
        plus: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><rect x="3" y="3" width="18" height="18" rx="4"/><path d="M12 8v8M8 12h8"/></svg>',
        dots: '<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="12" cy="5" r="2"/><circle cx="12" cy="12" r="2"/><circle cx="12" cy="19" r="2"/></svg>',
        hdots: '<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="5" cy="12" r="2"/><circle cx="12" cy="12" r="2"/><circle cx="19" cy="12" r="2"/></svg>',
        down: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v14"/><path d="m6 11 6 6 6-6"/><path d="M5 21h14"/></svg>',
        check: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="m5 12 5 5 9-10"/></svg>',
        x: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round"><path d="M18 6 6 18M6 6l12 12"/></svg>',
        globe: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/></svg>',
        copy: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/></svg>',
    };

    const CSS = `
.ipp { position: fixed; inset: 0; z-index: 120; display: flex; align-items: flex-end; justify-content: center; background: rgba(2, 6, 23, 0); transition: background .25s; }
.ipp.in { background: rgba(2, 6, 23, .55); }
.ipp-p { position: relative; width: 100%; max-width: 480px; max-height: 92dvh; overflow-y: auto; padding: 22px 18px calc(env(safe-area-inset-bottom, 0px) + 18px); border-radius: 26px 26px 0 0; text-align: center; color: var(--text); background: linear-gradient(var(--surface), var(--surface)), var(--bg, #fff); transform: translateY(100%); transition: transform .34s cubic-bezier(.2, .8, .2, 1); box-sizing: border-box; }
.ipp.in .ipp-p { transform: none; }
.ipp-x { position: absolute; top: 12px; left: 12px; width: 36px; height: 36px; border-radius: 50%; display: grid; place-items: center; color: var(--text2); background: var(--input-bg); border: 0; }
.ipp-x svg { width: 16px; height: 16px; }
.ipp-ic { position: relative; width: 84px; height: 84px; margin: 4px auto 12px; }
.ipp-ic img { width: 84px; height: 84px; border-radius: 22px; box-shadow: 0 14px 30px -12px rgba(15, 118, 110, .6); animation: ippBob 2.4s ease-in-out 2; }
.ipp-ic span { position: absolute; bottom: -6px; left: -6px; width: 32px; height: 32px; border-radius: 50%; display: grid; place-items: center; color: #fff; background: #10B981; border: 3px solid var(--surface); }
.ipp-ic span svg { width: 15px; height: 15px; }
@keyframes ippBob { 50% { transform: translateY(-6px); } }
.ipp h3 { margin: 0 0 6px; font-size: 20px; font-weight: 900; line-height: 1.5; }
.ipp-sub { margin: 0 0 14px; font-size: 13.5px; line-height: 1.8; color: var(--text2); }
.ipp-why { display: flex; justify-content: center; flex-wrap: wrap; gap: 6px; margin-bottom: 16px; }
.ipp-why span { padding: 5px 10px; border-radius: 10px; font-size: 12px; font-weight: 800; color: #047857; background: rgba(16, 185, 129, .12); }
.ipp-go { display: flex; align-items: center; justify-content: center; gap: 8px; width: 100%; height: 56px; border: 0; border-radius: 16px; font: inherit; font-size: 17px; font-weight: 900; color: #fff; text-decoration: none; background: linear-gradient(135deg, #10B981, #0F766E); box-shadow: 0 12px 26px -12px #10B981; }
.ipp-go svg { width: 22px; height: 22px; }
.ipp-go.alt { height: 48px; font-size: 15px; color: var(--text); background: var(--input-bg); box-shadow: none; margin-top: 8px; }
.ipp-later { margin-top: 10px; padding: 8px 14px; border: 0; background: none; font: inherit; font-size: 14px; font-weight: 800; color: var(--text2); }
.ipp-steps { display: flex; flex-direction: column; gap: 9px; margin: 2px 0 14px; text-align: right; }
.ipp-st { display: flex; align-items: center; gap: 12px; padding: 11px 12px; border-radius: 16px; background: var(--input-bg); border: 1px solid var(--border); animation: ippIn .4s both ease; }
.ipp-st:nth-child(2) { animation-delay: .08s; } .ipp-st:nth-child(3) { animation-delay: .16s; }
@keyframes ippIn { from { opacity: 0; transform: translateY(10px); } }
.ipp-st em { width: 30px; height: 30px; flex: none; border-radius: 50%; display: grid; place-items: center; font-style: normal; font-weight: 900; font-size: 14px; color: #fff; background: #0F766E; }
.ipp-st b { flex: 1; font-size: 14px; font-weight: 800; line-height: 1.6; }
.ipp-st i { width: 38px; height: 38px; flex: none; border-radius: 11px; display: grid; place-items: center; color: #0A84FF; background: var(--surface); border: 1px solid var(--border); }
.ipp-st i svg { width: 22px; height: 22px; }
.ipp-arrow { position: fixed; left: 50%; bottom: calc(env(safe-area-inset-bottom, 0px) + 6px); z-index: 121; width: 46px; height: 46px; margin-left: -23px; border-radius: 50%; display: grid; place-items: center; color: #fff; background: #0A84FF; box-shadow: 0 10px 24px -8px #0A84FF; animation: ippPoint 1s ease-in-out 6; pointer-events: none; }
.ipp-arrow.top { bottom: auto; top: calc(env(safe-area-inset-top, 0px) + 6px); left: auto; right: 14px; margin: 0; transform: rotate(180deg); animation-name: ippPointUp; }
.ipp-arrow svg { width: 24px; height: 24px; }
@keyframes ippPoint { 50% { transform: translateY(8px); } }
@keyframes ippPointUp { 0%, 100% { transform: rotate(180deg); } 50% { transform: rotate(180deg) translateY(8px); } }
.ipp-note { margin: 0 0 12px; padding: 10px 12px; border-radius: 14px; font-size: 13px; font-weight: 700; line-height: 1.8; color: #92400E; background: rgba(245, 158, 11, .13); text-align: right; }
.ipp-done { color: #047857; font-weight: 900; font-size: 15px; margin: 6px 0 0; }
@media (prefers-reduced-motion: reduce) { .ipp-ic img, .ipp-st, .ipp-arrow { animation: none; } }
`;

    const read = () => { try { return JSON.parse(localStorage.getItem(KEY) || '{}') || {}; } catch (e) { return {}; } };
    const save = (o) => { try { localStorage.setItem(KEY, JSON.stringify(o)); } catch (e) {} };
    const standalone = () => !!((window.matchMedia && window.matchMedia('(display-mode: standalone)').matches) || navigator.standalone);

    Object.assign(app, {
        // should the popup open now? (a new visitor, or 3 days after "بعدين", at most 3 times)
        installPopDue() {
            if (standalone() || (this._isNative && this._isNative()) || (this._wtn && this._wtn())) return false;
            if (!isIOS && !isAndroid && !this._installEvt) return false;          // a computer: only when the browser offers it
            const r = read();
            if (r.done || (r.n || 0) >= 3) return false;
            return !r.at || Date.now() - r.at > 3 * 86400000;
        },

        installPop(force) {
            if (!force && !this.installPopDue()) return;
            if (document.getElementById('installPop')) return;
            if (!document.getElementById('ippCss')) { const st = document.createElement('style'); st.id = 'ippCss'; st.textContent = CSS; document.head.appendChild(st); }
            const r = read();
            save({ n: (r.n || 0) + 1, at: Date.now() });
            this.hideInstallBar && this.hideInstallBar();
            const el = document.createElement('div');
            el.id = 'installPop'; el.className = 'ipp';
            el.innerHTML = `<div class="ipp-p" role="dialog" aria-label="ثبّت التطبيق">${this._ippBody()}</div>`;
            el.addEventListener('click', (e) => { if (e.target === el) this.installPopClose(); });
            document.body.appendChild(el);
            requestAnimationFrame(() => el.classList.add('in'));
            // Chrome may offer its install dialog a moment later: swap the steps for the one button
            if (!this._ippHooked) {
                this._ippHooked = true;
                window.addEventListener('beforeinstallprompt', () => { setTimeout(() => this._ippRefresh(), 0); });
                window.addEventListener('appinstalled', () => { save({ done: true }); this._ippDone(); });
            }
        },

        _ippHead(title, sub) {
            return `<button class="ipp-x" onclick="app.installPopClose()" aria-label="سد">${SVG.x}</button>
                <div class="ipp-ic"><img src="icons/icon-192.png" alt=""><span>${SVG.down}</span></div>
                <h3>${title}</h3><p class="ipp-sub">${sub}</p>`;
        },
        _ippWhy() { return '<div class="ipp-why"><span>ينفتح بضغطة من شاشتك</span><span>أسرع</span><span>إشعارات العطل والأخبار</span></div>'; },
        _ippSteps(list) { return `<div class="ipp-steps">${list.map((s, i) => `<div class="ipp-st"><em>${i + 1}</em><b>${s[0]}</b>${s[1] ? `<i>${s[1]}</i>` : ''}</div>`).join('')}</div>`; },
        _ippLater() { return '<button class="ipp-later" onclick="app.installPopClose()">بعدين</button>'; },

        _ippBody() {
            // inside Instagram, TikTok...: the page cannot be installed from there
            if (inApp) {
                const chrome = 'intent://' + location.host + location.pathname + location.search + '#Intent;scheme=https;package=com.android.chrome;end';
                return this._ippHead('افتح الموقع بالمتصفح حتى تثبّته', `انت فاتح الرابط من داخل ${appName}، ومن هنا ما يتثبت التطبيق.`) +
                    (isAndroid
                        ? `<a class="ipp-go" href="${chrome}">${SVG.globe}افتح بـ Chrome</a>` + this._ippSteps([['أو اضغط ' + (/Instagram/i.test(ua) ? '⋮' : '⋮ أو ⋯') + ' فوك واختار "فتح في Chrome" أو "فتح بالمتصفح"', SVG.dots]])
                        : this._ippSteps([['اضغط ⋯ فوك على اليمين', SVG.hdots], ['اختار "فتح في Safari" أو "فتح بالمتصفح"', SVG.globe], ['بالمتصفح راح يطلعلك شلون تثبّته', SVG.plus]])) +
                    `<button class="ipp-go alt" onclick="app._ippCopy()">${SVG.copy}نسخ الرابط</button>` + this._ippLater();
            }
            if (this._installEvt) {
                return this._ippHead('ثبّت التطبيق على تلفونك', 'ضغطة وحدة ويصير عندك أكـادمي السادس على شاشة التلفون مثل أي تطبيق.') + this._ippWhy() +
                    `<button class="ipp-go" onclick="app._ippInstall()">${SVG.down}ثبّت هسه</button>` + this._ippLater();
            }
            if (isIOS) {
                return this._ippHead('ثبّت التطبيق على الآيفون', 'الآيفون ما بيه زر تثبيت مباشر، بس 3 خطوات سهلة:') + this._ippWhy() +
                    this._ippSteps(iosChrome
                        ? [['اضغط زر المشاركة فوك يم الرابط', SVG.share], ['انزل واختار "إضافة إلى الشاشة الرئيسية"', SVG.plus], ['اضغط "إضافة"', SVG.check]]
                        : [['اضغط زر المشاركة تحت (أو ⋯ إذا ما شفته)', SVG.share], ['انزل واختار "إضافة إلى الشاشة الرئيسية"', SVG.plus], ['اضغط "إضافة" فوك', SVG.check]]) +
                    `<button class="ipp-go" onclick="app.installPopClose(true)">فهمت</button>` + this._ippLater();
            }
            // Android without the dialog (Firefox, or Chrome before it offers it)
            return this._ippHead('ثبّت التطبيق على تلفونك', 'خطوتين بس:') + this._ippWhy() +
                this._ippSteps([['اضغط ⋮ فوك على اليمين', SVG.dots], [firefox ? 'اختار "تثبيت"' : 'اختار "تثبيت التطبيق" أو "إضافة إلى الشاشة الرئيسية"', SVG.plus]]) +
                `<button class="ipp-go" onclick="app.installPopClose(true)">فهمت</button>` + this._ippLater();
        },

        // after "فهمت" on an iPhone: an arrow points at the share button for a few seconds
        _ippArrow() {
            document.getElementById('ippArrow')?.remove();
            if (!isIOS || inApp || this._installEvt) return;
            setTimeout(() => document.getElementById('ippArrow')?.remove(), 7000);
            const a = document.createElement('div');
            a.id = 'ippArrow'; a.className = 'ipp-arrow' + (iosChrome ? ' top' : '');
            a.innerHTML = SVG.down;
            document.body.appendChild(a);
        },
        _ippRefresh() {
            const p = document.querySelector('#installPop .ipp-p');
            if (p && this._installEvt && !inApp) p.innerHTML = this._ippBody();
        },
        async _ippInstall() {
            const e = this._installEvt;
            if (!e) return this._ippRefresh();
            this._installEvt = null;
            try {
                e.prompt();
                const c = await e.userChoice;
                if (c && c.outcome === 'accepted') { save({ done: true }); this._ippDone(); return; }
            } catch (err) {}
            this.installPopClose();
        },
        _ippDone() {
            const p = document.querySelector('#installPop .ipp-p');
            if (!p) { this.showToast && this.showToast('تثبّت التطبيق على شاشتك'); return; }
            p.innerHTML = this._ippHead('تم التثبيت!', 'راح تلكى أكـادمي السادس على شاشة تلفونك.') + `<button class="ipp-go" onclick="app.installPopClose()">تمام</button>`;
            document.getElementById('ippArrow')?.remove();
        },
        async _ippCopy() {
            const u = location.href.split('#')[0];
            try { await navigator.clipboard.writeText(u); this.showToast('انتسخ الرابط، الصقه بالمتصفح'); }
            catch (e) { window.prompt('انسخ الرابط:', u); }
        },
        installPopClose(understood) {
            document.getElementById('ippArrow')?.remove();
            if (understood) { const r = read(); save({ n: Math.max(r.n || 0, 2), at: Date.now() }); this._ippArrow(); }
            const el = document.getElementById('installPop');
            if (!el) return;
            el.classList.remove('in');
            setTimeout(() => el.remove(), 300);
        },
    });
})();
