// "Install the app" popup for the website (never inside the installed app or the Android/iPhone app).
// A new visitor sees it a few seconds after the page opens; "بعدين" shows it again after 3 days, at most 3 times.
// No explanations: one "تثبيت" button that installs straight away.
//   Android Chrome / Edge / Samsung (and computers): the popup comes only once the browser offers installing, and the
//     button opens the browser's own install;
//   inside Instagram / TikTok / Facebook / Snapchat on Android: the button opens the site in Chrome;
//   iPhone: Apple lets no website install itself, so one line (Share, then "Add to Home Screen").
// Loaded on demand by app._need('install').
(function () {
    const KEY = 'isp_inst_pop2';
    const ua = navigator.userAgent || '';
    const isIOS = /iPhone|iPad|iPod/i.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
    const isAndroid = /Android/i.test(ua);
    const inApp = /Instagram|FBAN|FBAV|FB_IAB|FBIOS|musical_ly|Bytedance|TikTok|trill|Snapchat|Line\/|; wv\)/i.test(ua);
    const appName = /Instagram/i.test(ua) ? 'انستكرام' : /musical_ly|Bytedance|TikTok|trill/i.test(ua) ? 'تيك توك' : /FBAN|FBAV|FB_IAB|FBIOS/i.test(ua) ? 'فيسبوك' : /Snapchat/i.test(ua) ? 'سناب شات' : 'تطبيق ثاني';
    const iosChrome = isIOS && /CriOS|EdgiOS|FxiOS|OPiOS/i.test(ua);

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
.ipp-sh { display: inline-grid; place-items: center; width: 30px; height: 30px; margin: 0 2px; vertical-align: middle; border-radius: 9px; color: #0A84FF; background: var(--input-bg); }
.ipp-sh svg { width: 18px; height: 18px; }
.ipp-go.wait { opacity: .8; font-size: 15px; }
.ipp-go.ready { animation: ippReady .6s ease 2; }
@keyframes ippReady { 50% { transform: scale(1.04); } }
.ipp-spin { width: 18px; height: 18px; border-radius: 50%; border: 2.5px solid rgba(255, 255, 255, .4); border-top-color: #fff; animation: iniSpin .8s linear infinite; }
@keyframes iniSpin { to { transform: rotate(360deg); } }
/* the iPhone picture guide */
.ipt { display: flex; gap: 10px; overflow-x: auto; scroll-snap-type: x mandatory; scrollbar-width: none; margin: 0 -18px; padding: 2px 18px 4px; }
.ipt::-webkit-scrollbar { display: none; }
.ipt-card { flex: 0 0 100%; scroll-snap-align: center; display: flex; flex-direction: column; gap: 10px; box-sizing: border-box; }
.ipt-cap { display: flex; align-items: center; gap: 9px; justify-content: center; font-size: 15.5px; font-weight: 800; line-height: 1.5; }
.ipt-cap em { width: 28px; height: 28px; flex: none; border-radius: 50%; display: grid; place-items: center; font-style: normal; font-weight: 900; font-size: 14px; color: #fff; background: #0A84FF; }
.ipt-cap b { color: #0A84FF; }
.ipt-scr { position: relative; height: 176px; border-radius: 22px; overflow: hidden; background: #F2F2F7; border: 6px solid #1C1C1E; box-sizing: border-box; display: flex; flex-direction: column; justify-content: flex-end; direction: rtl; }
.ipt-page { flex: 1; padding: 12px; display: flex; flex-direction: column; gap: 7px; align-items: flex-start; }
.ipt-page img { width: 34px; height: 34px; border-radius: 9px; }
.ipt-page i { display: block; width: 80%; height: 9px; border-radius: 5px; background: #D9D9E0; }
.ipt-page i.s { width: 50%; }
.ipt-bar { display: flex; align-items: center; gap: 6px; padding: 8px 8px 10px; background: rgba(255, 255, 255, .92); direction: ltr; }
.ipt-b { width: 32px; height: 32px; flex: none; border-radius: 50%; display: grid; place-items: center; background: #E5E5EA; color: #3A3A3C; font-size: 16px; font-weight: 700; }
.ipt-url { flex: 1; min-width: 0; height: 34px; display: flex; align-items: center; gap: 6px; padding: 0 8px; border-radius: 17px; background: #E5E5EA; color: #3A3A3C; }
.ipt-url small { flex: 1; min-width: 0; font-size: 11px; font-weight: 700; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.ipt-url > b { position: relative; width: 26px; height: 26px; display: grid; place-items: center; border-radius: 8px; font-size: 17px; }
.ipt-menu { margin: 10px; border-radius: 14px; overflow: visible; background: #fff; box-shadow: 0 8px 24px -10px rgba(0, 0, 0, .35); }
.ipt-menu > div { position: relative; display: flex; align-items: center; justify-content: space-between; gap: 8px; padding: 0 12px; height: 34px; font-size: 13px; font-weight: 700; color: #1C1C1E; border-bottom: 1px solid #E5E5EA; }
.ipt-menu > div:last-child { border-bottom: 0; }
.ipt-menu span { display: grid; place-items: center; width: 20px; color: #0A84FF; font-size: 15px; }
.ipt-menu span svg { width: 17px; height: 17px; }
.ipt-add { flex: 1; display: flex; flex-direction: column; background: #F2F2F7; }
.ipt-top { position: relative; display: flex; align-items: center; justify-content: space-between; padding: 10px 12px; font-size: 12.5px; color: #0A84FF; font-weight: 700; background: #fff; }
.ipt-top b { color: #1C1C1E; font-size: 12px; }
.ipt-app { display: flex; align-items: center; gap: 10px; margin: 12px; padding: 10px; border-radius: 12px; background: #fff; text-align: right; }
.ipt-app img { width: 44px; height: 44px; border-radius: 11px; }
.ipt-app b { display: block; font-size: 13.5px; color: #1C1C1E; }
.ipt-app small { font-size: 10.5px; color: #8E8E93; }
.ipt-hot { position: relative; z-index: 1; background: rgba(10, 132, 255, .14) !important; color: #0A84FF !important; box-shadow: 0 0 0 2px #0A84FF; animation: iptGlow 1.4s ease-in-out infinite; }
.ipt-hot.add { padding: 3px 9px; border-radius: 9px; font-weight: 900; }
@keyframes iptGlow { 50% { box-shadow: 0 0 0 5px rgba(10, 132, 255, .35); } }
.ipt-fin { position: absolute; z-index: 2; bottom: -18px; left: 50%; font-size: 26px; transform: translateX(-30%); animation: iptTap 1.4s ease-in-out infinite; pointer-events: none; filter: drop-shadow(0 3px 4px rgba(0, 0, 0, .3)); }
.ipt-menu .ipt-fin { bottom: auto; top: 2px; left: 22%; }
.ipt-top .ipt-fin { bottom: -22px; left: 40%; }
@keyframes iptTap { 0%, 100% { transform: translate(-30%, 6px); } 50% { transform: translate(-30%, -2px) scale(.92); } }
.ipt-alt { display: flex; align-items: center; justify-content: center; gap: 4px; font-size: 11.5px; font-weight: 700; color: var(--text2); }
.ipt-alt svg { width: 15px; height: 15px; color: #0A84FF; }
.ipt-dots { display: flex; justify-content: center; gap: 6px; margin: 10px 0 12px; }
.ipt-dots i { width: 7px; height: 7px; border-radius: 4px; background: var(--border); transition: width .25s, background .25s; cursor: pointer; }
.ipt-dots i.on { width: 20px; background: #0A84FF; }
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
            // a computer: only when the browser offers installing
            if (!isIOS && !isAndroid && !inApp && !this._installEvt) {
                if (!this._ippWaiting) {
                    this._ippWaiting = true;
                    window.addEventListener('beforeinstallprompt', () => setTimeout(() => this.installPop(), 600));
                }
                return;
            }
            if (!document.getElementById('ippCss')) { const st = document.createElement('style'); st.id = 'ippCss'; st.textContent = CSS; document.head.appendChild(st); }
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
                <h3>${title}</h3>${sub ? `<p class="ipp-sub">${sub}</p>` : '<div style="height:12px"></div>'}`;
        },
        _ippLater() { return '<button class="ipp-later" onclick="app.installPopClose()">بعدين</button>'; },

        _ippBody() {
            // inside Instagram, TikTok...: one button that opens the site in Chrome (Android), where installing is one tap
            if (inApp) {
                const chrome = 'intent://' + location.host + location.pathname + location.search + '#Intent;scheme=https;package=com.android.chrome;end';
                return this._ippHead('ثبّت أكـادمي السادس', '') +
                    (isAndroid ? `<a class="ipp-go" href="${chrome}">${SVG.down}تثبيت</a>` : `<button class="ipp-go" onclick="app._ippCopy()">${SVG.copy}انسخ الرابط وافتحه بـ Safari</button>`) + this._ippLater();
            }
            if (this._installEvt) return this._ippHead('ثبّت أكـادمي السادس', '') + `<button class="ipp-go" id="ippGo" onclick="app._ippInstall()">${SVG.down}تثبيت</button>` + this._ippLater();
            // Android before Chrome offers installing (it waits for a tap and some seconds on the page): the button gets ready by itself
            if (isAndroid) {
                this._ippWaitOffer();
                return this._ippHead('ثبّت أكـادمي السادس', '') + `<button class="ipp-go wait" id="ippGo" onclick="app._ippInstall()"><span class="ipp-spin"></span>لحظة، يتجهز التثبيت...</button><p class="ipp-sub" id="ippHint" style="margin:10px 0 0;display:none"></p>` + this._ippLater();
            }
            // iPhone: Apple lets no website install itself; a picture guide of Safari, card by card
            setTimeout(() => this._ippTour(), 50);
            return `<button class="ipp-x" onclick="app.installPopClose()" aria-label="سد">${SVG.x}</button>
                <h3 style="margin-top:6px">ثبّت أكـادمي السادس على الآيفون</h3><p class="ipp-sub" style="margin-bottom:10px">4 ضغطات بـ Safari، شوف الصور:</p>
                ${this._ippCards()}
                <button class="ipp-go" onclick="app.installPopClose(true)">فهمت، خليني أثبّته</button>` + this._ippLater();
        },

        // drawn pictures of Safari (not screenshots): the thing to tap glows, with a finger on it
        _ippCards() {
            const fin = '<span class="ipt-fin">👆</span>';
            const cards = [
                ['اضغط <b>≡</b> يم الرابط تحت', `<div class="ipt-scr"><div class="ipt-page"><img src="icons/icon-192.png" alt=""><i></i><i></i><i class="s"></i></div>
                    <div class="ipt-bar"><span class="ipt-b">⧉</span><span class="ipt-url"><span>↻</span><small>efcegxsax-glitch.github.io</small><b class="ipt-hot">≡${fin}</b></span><span class="ipt-b">›</span></div></div>
                    <small class="ipt-alt">بالآيفونات الأقدم: زر المشاركة ${SVG.share} بنص الشريط تحت</small>`],
                ['اختار <b>مشاركة</b>', `<div class="ipt-scr"><div class="ipt-menu"><div>إضافة إلى المفضلة <span>☆</span></div><div class="ipt-hot">مشاركة <span>${SVG.share}</span>${fin}</div><div>البحث في الصفحة <span>⌕</span></div><div>إعدادات الموقع <span>⚙</span></div></div></div>`],
                ['انزل واختار <b>إضافة إلى الشاشة الرئيسية</b>', `<div class="ipt-scr"><div class="ipt-menu"><div>نسخ <span>${SVG.copy}</span></div><div>إضافة إلى قائمة القراءة <span>◎</span></div><div class="ipt-hot">إضافة إلى الشاشة الرئيسية <span>${SVG.plus}</span>${fin}</div><div>طباعة <span>⎙</span></div></div></div>`],
                ['اضغط <b>إضافة</b> فوك', `<div class="ipt-scr"><div class="ipt-add"><div class="ipt-top"><span>إلغاء</span><b>إضافة إلى الشاشة الرئيسية</b><span class="ipt-hot add">إضافة${fin}</span></div>
                    <div class="ipt-app"><img src="icons/icon-192.png" alt=""><div><b>أكـادمي السادس</b><small>efcegxsax-glitch.github.io</small></div></div></div></div>`],
            ];
            return `<div class="ipt" id="ipTour">${cards.map((c, i) => `<div class="ipt-card"><div class="ipt-cap"><em>${i + 1}</em><span>${c[0]}</span></div>${c[1]}</div>`).join('')}</div>
                <div class="ipt-dots" id="ipDots">${cards.map((c, i) => `<i class="${i ? '' : 'on'}" onclick="app._ippGo(${i})"></i>`).join('')}</div>`;
        },
        // the cards move by themselves every 3.2 s (a swipe or a dot takes over)
        _ippTour() {
            const t = document.getElementById('ipTour');
            if (!t) return;
            clearInterval(this._ipTI);
            let i = 0;
            const dots = () => { const n = Math.round(Math.abs(t.scrollLeft) / t.clientWidth); document.querySelectorAll('#ipDots i').forEach((d, k) => d.classList.toggle('on', k === n)); };
            t.addEventListener('scroll', dots, { passive: true });
            t.addEventListener('touchstart', () => clearInterval(this._ipTI), { passive: true, once: true });
            this._ipTI = setInterval(() => {
                if (!document.getElementById('ipTour')) return clearInterval(this._ipTI);
                i = (Math.round(Math.abs(t.scrollLeft) / t.clientWidth) + 1) % t.children.length;
                this._ippGo(i, true);
            }, 3200);
        },
        _ippGo(i, auto) {
            const t = document.getElementById('ipTour');
            if (!t) return;
            if (!auto) clearInterval(this._ipTI);
            const card = t.children[i];
            if (card) card.scrollIntoView({ behavior: 'smooth', block: 'nearest', inline: 'center' });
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
            if (p && this._installEvt && !inApp) { p.innerHTML = this._ippBody(); document.getElementById('ippGo')?.classList.add('ready'); }
        },
        // Chrome has not offered installing yet: wait for it (a tap on the page counts); after 40s it is not coming
        // (already installed, or Chrome said no): then the one place it can be done from
        _ippWaitOffer() {
            clearTimeout(this._ippT);
            this._ippT = setTimeout(() => {
                if (this._installEvt) return;
                const g = document.getElementById('ippGo'), h = document.getElementById('ippHint');
                if (!g || !h) return;
                g.outerHTML = `<button class="ipp-go" onclick="app.installPopClose(true)">تمام</button>`;
                h.style.display = '';
                h.innerHTML = 'من قائمة <b>⋮</b> فوك اختار "تثبيت التطبيق"';
            }, 40000);
        },
        async _ippInstall() {
            const e = this._installEvt;
            if (!e) return;            // still getting ready: the tap itself helps Chrome offer it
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
        // counted only when the visitor answers it (a popup lost to a page reload shows again next time)
        installPopClose(understood) {
            document.getElementById('ippArrow')?.remove();
            const r = read();
            if (!r.done) save({ n: understood ? Math.max((r.n || 0) + 1, 2) : (r.n || 0) + 1, at: Date.now() });
            if (understood) this._ippArrow();
            const el = document.getElementById('installPop');
            if (!el) return;
            el.classList.remove('in');
            setTimeout(() => el.remove(), 300);
        },
    });
})();
