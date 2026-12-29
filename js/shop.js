// المتجر: categories and products the admin publishes from the panel (admin.html, المتجر).
// shop/cats/{id} = { n, o }; shop/items/{id} = { n, d?, cat, img, pd?, price?, tt?, buy?, h?, o?, at };
// pd is the price in dinar; the price in points is pd x shop/rate (points per dinar), so changing
// the rate reprices everything. The cart (on the device) becomes an order in shopOrders/{id},
// paid in points in the same write or cash on delivery; shopMine/{uid} lists the student's orders.
// shop/imgs/{id} = the full picture, read only when a product is opened. Products show in
// columns under their category; a product opens with a clear picture, its description, its
// TikTok video (played inside the app when the link names the video) and an order link.
// Loaded on demand by app._need('shop').
(function () {
    // An older saved app.js can sit next to this newer file (the phone kept the old copy). Keep working with a plain link,
    // then clear the saved copies and reload once so both files match again.
    if (typeof app.tgAttrs !== 'function') {
        app.tgAttrs = (u) => 'href="' + escapeHtml(String(u || '')) + '" target="_blank" rel="noopener noreferrer"';
        try {
            if (!sessionStorage.getItem('isp_skew2')) {
                sessionStorage.setItem('isp_skew2', '1');
                const done = () => location.reload();
                Promise.all([
                    navigator.serviceWorker ? navigator.serviceWorker.getRegistrations().then((rs) => Promise.all(rs.map((r) => r.unregister()))) : null,
                    window.caches ? caches.keys().then((ks) => Promise.all(ks.map((k) => caches.delete(k)))) : null,
                ].map((q) => (q ? q.catch(() => {}) : q))).then(done, done);
            }
        } catch (e) {}
    }
    const esc = (s) => escapeHtml(String(s == null ? '' : s));
    const https = (u) => (/^https:\/\/[^\s"'<>]+$/.test(String(u || '')) ? String(u) : '');
    const imgSrc = (u) => (/^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/.test(String(u || '')) ? u : https(u));
    const ttId = (u) => { const m = String(u || '').match(/\/video\/(\d{6,25})/); return m ? m[1] : ''; };
    const PER_SECTION = 6, RATE = 10;
    // where a student who asked for a giveaway can reach us
    const IG_URL = 'https://www.instagram.com/x.hxw/', TG_GROUP = 'https://t.me/+KwrFFCt8Hts3ZTgy';
    const IG_SVG = '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="2.5" y="2.5" width="19" height="19" rx="5.5" fill="none" stroke="currentColor" stroke-width="2"/><circle cx="12" cy="12" r="4.3" fill="none" stroke="currentColor" stroke-width="2"/><circle cx="17.4" cy="6.6" r="1.3" fill="currentColor"/></svg>';
    const TG_SVG = '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M21.9 4.6 18.7 19.7c-.2 1.1-.9 1.3-1.8.8l-4.9-3.6-2.4 2.3c-.3.3-.5.5-1 .5l.4-5L18 6.5c.4-.4-.1-.6-.6-.2L6.2 13.4 1.4 11.9c-1-.3-1.1-1 .2-1.5L20.5 3.1c.9-.3 1.6.2 1.4 1.5Z"/></svg>';
    const contactBtns = (sm) => sm
        ? `<div class="ini-contact sm"><a class="ini-cbtn ig" href="${IG_URL}" target="_blank" rel="noopener noreferrer">${IG_SVG}<b>انستكرام</b></a><a class="ini-cbtn tg" ${app.tgAttrs(TG_GROUP)}>${TG_SVG}<b>تلكرام</b></a></div>`
        : `<div class="ini-contact"><a class="ini-cbtn ig" href="${IG_URL}" target="_blank" rel="noopener noreferrer">${IG_SVG}<span><b>تواصل معي انستكرام</b><small dir="ltr">@x.hxw</small></span></a>
        <a class="ini-cbtn tg" ${app.tgAttrs(TG_GROUP)}>${TG_SVG}<span><b>تواصل تلكرام</b><small>مجموعتنا على التلكرام</small></span></a></div>`;
    const fmt = (n) => Math.round(Number(n) || 0).toLocaleString('en-US');
    const PHONE = /^(\+?964|0)?7[0-9]{9}$/;
    const ST = { new: ['جديد', 'clock'], prep: ['يتجهز', 'package'], sent: ['بالطريق', 'truck'], done: ['وصل', 'circle-check'], cancel: ['ملغي', 'circle-x'] };

    Object.assign(app, {
        shOpen() {
            if (!this._sh) {
                let tab = 'shop';
                try { const t0 = localStorage.getItem('shTab'); tab = t0 === 'ini' || t0 === 'rw' ? t0 : 'shop'; } catch (e) {}
                this._sh = { cats: [], items: [], cat: '', q: '', full: {}, cl: false, il: false, rate: RATE, tab, inits: [], nl: false, joins: {} };
            }
            this._shListen();
            if (!this._shVis) {
                // back from Telegram while the check screen waits: ask again (the answer may have come while the app slept)
                this._shVis = true;
                document.addEventListener('visibilitychange', () => {
                    const g = this._sh && this._sh.gate;
                    if (document.visibilityState === 'visible' && g && (g.step === 'wait' || g.step === 'join' || g.step === 'no')) this._iniTgRun(g.id, true);
                });
            }
            this._shTabs();
            this._shRender();
            this._shCartBadge();
        },

        _shListen() {
            const s = this._sh;
            if (s.off || !window.firebaseDb) { if (!window.firebaseDb) { s.cl = s.il = true; } return; }
            const { ref, onValue } = window.firebaseDbHelpers;
            const offC = onValue(ref(window.firebaseDb, 'shop/cats'), (snap) => {
                const v = snap.val() || {};
                s.cats = Object.keys(v).filter((id) => v[id] && v[id].n).map((id) => ({ id, n: String(v[id].n), o: Number(v[id].o) || 0 }))
                    .sort((a, b) => a.o - b.o || a.n.localeCompare(b.n, 'ar'));
                s.cl = true;
                if (this.currentView === 'storeView') this._shRender();
            }, () => { s.cl = true; this._shRender(); });
            const offI = onValue(ref(window.firebaseDb, 'shop/items'), (snap) => {
                const v = snap.val() || {};
                s.items = Object.keys(v).map((id) => Object.assign({ id }, v[id])).filter((x) => x && x.n && imgSrc(x.img) && !x.h)
                    .sort((a, b) => (Number(a.o) || 0) - (Number(b.o) || 0) || (Number(b.at) || 0) - (Number(a.at) || 0));
                s.il = true;
                if (this.currentView === 'storeView') this._shRender();
            }, () => { s.il = true; this._shRender(); });
            const offR = onValue(ref(window.firebaseDb, 'shop/rate'), (snap) => {
                const r = Number(snap.val());
                s.rate = r > 0 ? r : RATE;
                if (this.currentView === 'storeView') this._shRender();
            }, () => {});
            const offN = onValue(ref(window.firebaseDb, 'shop/inits'), (snap) => {
                const v = snap.val() || {};
                s.inits = Object.keys(v).map((id) => Object.assign({ id }, v[id])).filter((x) => x && x.t && !x.h)
                    .sort((a, b) => (Number(a.o) || 0) - (Number(b.o) || 0) || (Number(b.at) || 0) - (Number(a.at) || 0));
                s.nl = true;
                this._shTabs();
                if (this.currentView === 'storeView' && s.tab === 'ini') this._shRender();
            }, () => { s.nl = true; this._shRender(); });
            const offT = onValue(ref(window.firebaseDb, 'shop/initTg'), (snap) => { s.tg = snap.val() || {}; }, () => {});
            const offNote = onValue(ref(window.firebaseDb, 'shop/initNote'), (snap) => { s.note = snap.val() || ''; }, () => {});
            const offDon = onValue(ref(window.firebaseDb, 'shop/donCfg'), (snap) => { s.don = snap.val() || {}; if (this.currentView === 'storeView' && s.tab === 'ini') this._iniRender(); }, () => {});
            const offExtra = onValue(ref(window.firebaseDb, 'shop/initExtra'), (snap) => {
                s.extra = snap.val() || {};
                if (this.currentView === 'storeView' && s.tab === 'ini') this._iniRender();
            }, () => {});
            const offStats = onValue(ref(window.firebaseDb, 'shop/initStats'), (snap) => {
                s.stats = snap.val() || {};
                if (this.currentView === 'storeView' && s.tab === 'ini') this._iniRender();
            }, () => {});
            s.off = () => { offC(); offI(); offR(); offN(); offT(); offNote(); offDon(); offStats(); offExtra(); if (s.offTm) s.offTm(); if (s.offMine) s.offMine(); if (s.offJ) s.offJ(); Object.values(s.reqOff || {}).forEach((f) => f()); };
        },

        _shRender() {
            const s = this._sh, body = document.getElementById('shBody'), chips = document.getElementById('shCats');
            if (!body || !s) return;
            if (s.tab === 'ini') return this._iniRender();
            if (s.tab === 'rw') {
                if (typeof this._rwRender === 'function') return this._rwRender();
                body.innerHTML = '<div class="sh-load">' + '<i></i>'.repeat(4) + '</div>';
                this._need('rewards').then(() => { if (this._sh.tab === 'rw') this._rwRender(); }, () => { body.innerHTML = '<p class="sh-empty">ما انفتحت، تأكد من النت وارجع جرب</p>'; });
                return;
            }
            if (!s.cl || !s.il) { body.innerHTML = '<div class="sh-load">' + '<i></i>'.repeat(4) + '</div>'; return; }
            const byCat = {};
            s.items.forEach((x) => { (byCat[x.cat] = byCat[x.cat] || []).push(x); });
            const cats = s.cats.filter((c) => byCat[c.id]);
            const other = s.items.filter((x) => !s.cats.some((c) => c.id === x.cat));
            if (other.length) { cats.push({ id: '_other', n: 'منتجات ثانية' }); byCat._other = other; }
            if (s.cat && !byCat[s.cat]) s.cat = '';
            const sub = document.getElementById('shSub');
            if (sub) sub.textContent = s.items.length ? s.items.length + ' منتج' + (cats.length ? ' · ' + cats.length + ' أقسام' : '') : '';
            if (chips) {
                chips.innerHTML = cats.length > 1 ? `<button class="${s.cat ? '' : 'on'}" onclick="app.shCat('')">الكل</button>` + cats.map((c) =>
                    `<button class="${s.cat === c.id ? 'on' : ''}" onclick="app.shCat(${jsArg(c.id)})">${esc(c.n)}<small>${byCat[c.id].length}</small></button>`).join('') : '';
                chips.classList.toggle('hidden', cats.length < 2);
            }
            if (!s.items.length) {
                body.innerHTML = `<div class="sh-empty"><span><i data-lucide="store"></i></span><b>المتجر يتجهز</b><p>المنتجات راح تنزل قريباً إن شاء الله.</p></div>`;
                lucide.createIcons();
                return;
            }
            const q = s.q.trim().toLowerCase();
            let html;
            if (q) {
                const found = s.items.filter((x) => (x.n + ' ' + (x.d || '')).toLowerCase().includes(q));
                html = found.length ? `<div class="sh-grid">${found.map((x) => this._shCard(x)).join('')}</div>` : `<p class="sh-none">ماكو منتج بهذا الاسم.</p>`;
            } else if (s.cat) {
                html = `<div class="sh-grid">${byCat[s.cat].map((x) => this._shCard(x)).join('')}</div>`;
            } else {
                html = cats.map((c) => {
                    const list = byCat[c.id], more = list.length > PER_SECTION;
                    return `<section class="sh-sec"><div class="sh-sec-h"><b>${esc(c.n)}</b>${more || cats.length > 1 ? `<button onclick="app.shCat(${jsArg(c.id)})">${more ? 'الكل (' + list.length + ')' : list.length + ' منتج'}<i data-lucide="chevron-left"></i></button>` : ''}</div>
                        <div class="sh-grid">${list.slice(0, PER_SECTION).map((x) => this._shCard(x)).join('')}</div></section>`;
                }).join('');
            }
            body.innerHTML = html;
            lucide.createIcons();
        },

        // price in points, from the price in dinar and the current rate
        _shPts(x) { return x && Number(x.pd) > 0 ? Math.round(Number(x.pd) * (this._sh.rate || RATE)) : 0; },

        _shCard(x) {
            const pts = this._shPts(x);
            return `<div class="sh-card" role="button" tabindex="0" onclick="app.shShow(${jsArg(x.id)})">
                <span class="sh-img"><img src="${esc(imgSrc(x.img))}" alt="${esc(x.n)}" loading="lazy" decoding="async">${https(x.tt) ? '<span class="sh-tt"><i data-lucide="play"></i>فيديو</span>' : ''}
                    ${pts ? `<button class="sh-add" onclick="event.stopPropagation(); app.shAdd(${jsArg(x.id)}, 1, this)" aria-label="أضف للسلة"><i data-lucide="plus"></i></button>` : ''}</span>
                <span class="sh-info"><b dir="auto">${esc(x.n)}</b>${x.d ? `<small dir="auto">${esc(x.d)}</small>` : ''}
                    ${pts ? `<em>${fmt(x.pd)} د.ع</em><i class="sh-pts">${fmt(pts)} نقطة</i>` : x.price ? `<em>${esc(x.price)}</em>` : ''}</span>
            </div>`;
        },

        shCat(id) {
            this._sh.cat = id; this._sh.q = '';
            const inp = document.getElementById('shSearch'); if (inp) inp.value = '';
            this._shRender();
            const bar = document.getElementById('shCats');
            bar?.querySelector('.on')?.scrollIntoView({ inline: 'center', block: 'nearest', behavior: 'smooth' });
            window.scrollTo({ top: 0, behavior: 'smooth' });
        },
        shSearch(v) { this._sh.q = String(v || ''); clearTimeout(this._shT); this._shT = setTimeout(() => this._shRender(), 150); },

        // ---------- one product ----------
        async shShow(id) {
            const s = this._sh, x = s.items.find((y) => y.id === id);
            if (!x) return;
            const cat = s.cats.find((c) => c.id === x.cat), tt = https(x.tt), buy = https(x.buy), vid = ttId(tt);
            this.shClose();
            const el = document.createElement('div');
            el.id = 'shSheet'; el.className = 'sh-sheet';
            el.innerHTML = `<div class="sh-panel" role="dialog" aria-label="${esc(x.n)}">
                <button class="sh-x" onclick="app.shClose()" aria-label="سد"><i data-lucide="x"></i></button>
                <button class="sh-hero" onclick="app.shZoom()" aria-label="كبّر الصورة"><img id="shFull" src="${esc(imgSrc(x.img))}" alt="${esc(x.n)}"></button>
                <div class="sh-d">
                    ${cat ? `<small class="sh-cat">${esc(cat.n)}</small>` : ''}
                    <h2 dir="auto">${esc(x.n)}</h2>
                    ${this._shPts(x) ? `<div class="sh-prices"><span class="sh-price">${fmt(x.pd)} د.ع</span><span class="sh-price pts">${fmt(this._shPts(x))} نقطة</span></div>` : x.price ? `<span class="sh-price">${esc(x.price)}</span>` : ''}
                    ${x.d ? `<p dir="auto">${esc(x.d)}</p>` : ''}
                    ${tt ? `<div class="sh-vid" id="shVid">${vid ? `<button class="sh-play" onclick="app.shPlay(${jsArg(vid)})"><span><i data-lucide="play"></i></span><b>شوف فيديو المنتج</b><small>من تيك توك</small></button>`
                        : `<a class="sh-play" href="${esc(tt)}" target="_blank" rel="noopener noreferrer"><span><i data-lucide="play"></i></span><b>شوف فيديو المنتج</b><small>يفتح بتيك توك</small></a>`}</div>` : ''}
                    ${this._shPts(x) ? `<div class="sh-buyrow">
                        <div class="sh-qty"><button onclick="app.shQty(1)" aria-label="زيد"><i data-lucide="plus"></i></button><b id="shQ">1</b><button onclick="app.shQty(-1)" aria-label="نقّص"><i data-lucide="minus"></i></button></div>
                        <button class="sh-buy" onclick="app.shAdd(${jsArg(x.id)}, 0, this)"><i data-lucide="shopping-cart"></i>أضف للسلة</button>
                    </div>
                    <button class="sh-buy ghost" onclick="app.shAdd(${jsArg(x.id)}, 0); app.shCartOpen()">اطلب هسه</button>` : ''}
                    ${buy ? `<a class="sh-buy ${this._shPts(x) ? 'ghost' : ''}" href="${esc(buy)}" target="_blank" rel="noopener noreferrer"><i data-lucide="message-circle"></i>${this._shPts(x) ? 'اسألنا عن المنتج' : 'اطلب المنتج'}</a>` : ''}
                </div>
            </div>`;
            el.addEventListener('click', (e) => { if (e.target === el) this.shClose(); });
            document.body.appendChild(el);
            document.body.classList.add('sh-open');
            lucide.createIcons();
            requestAnimationFrame(() => el.classList.add('in'));
            s.open = id;
            // the full picture, once
            if (s.full[id] === undefined && window.firebaseDb) {
                try {
                    const { ref, get } = window.firebaseDbHelpers;
                    const snap = await get(ref(window.firebaseDb, 'shop/imgs/' + id));
                    s.full[id] = imgSrc(snap.val()) || '';
                } catch (e) { s.full[id] = ''; }
            }
            const img = document.getElementById('shFull');
            if (img && s.open === id && s.full[id]) img.src = s.full[id];
        },

        shPlay(vid) {
            const box = document.getElementById('shVid'), x = this._sh.items.find((y) => y.id === this._sh.open);
            if (!box || !/^\d+$/.test(vid)) return;
            box.innerHTML = `<div class="sh-frame"><iframe src="https://www.tiktok.com/embed/v2/${vid}?lang=ar" allow="encrypted-media; fullscreen; autoplay; picture-in-picture" allowfullscreen title="فيديو المنتج"></iframe></div>
                ${x && https(x.tt) ? `<a class="sh-open-tt" href="${esc(https(x.tt))}" target="_blank" rel="noopener noreferrer">افتحه بتطبيق تيك توك</a>` : ''}`;
        },

        shZoom() {
            const img = document.getElementById('shFull');
            if (!img) return;
            const lb = document.createElement('div');
            lb.className = 'sh-lb';
            lb.innerHTML = `<img src="${esc(img.src)}" alt=""><button aria-label="سد"><i data-lucide="x"></i></button>`;
            lb.addEventListener('click', (e) => {
                const im = lb.querySelector('img');
                if (e.target === im) { im.classList.toggle('big'); return; }
                lb.remove();
            });
            document.body.appendChild(lb);
            lucide.createIcons();
        },

        shQty(d) { const el = document.getElementById('shQ'); if (el) el.textContent = Math.max(1, Math.min(20, (Number(el.textContent) || 1) + d)); },

        // ---------- the cart (on the device) ----------
        _shCartKey() { return 'isp_shopcart_' + (this.authUid || 'guest'); },
        _shCart() { try { const v = JSON.parse(localStorage.getItem(this._shCartKey()) || '{}'); return v && typeof v === 'object' && !Array.isArray(v) ? v : {}; } catch (e) { return {}; } },
        _shCartSave(c) { try { localStorage.setItem(this._shCartKey(), JSON.stringify(c)); } catch (e) {} this._shCartBadge(); },
        // lines of products still for sale, with today's prices
        _shLines() {
            const c = this._shCart(), items = (this._sh && this._sh.items) || [];
            return Object.keys(c).map((id) => ({ x: items.find((y) => y.id === id), q: Math.max(1, Math.min(20, Number(c[id]) || 1)), id })).filter((l) => l.x && this._shPts(l.x));
        },
        _shCartBadge() {
            const n = this._sh ? this._shLines().reduce((a, l) => a + l.q, 0) : Object.values(this._shCart()).reduce((a, q) => a + (Number(q) || 0), 0);
            document.querySelectorAll('#shCartN, #navStoreCartBadge').forEach((b) => { b.textContent = n; b.classList.toggle('hidden', !n); });
        },
        shAdd(id, q, btn) {
            const x = this._sh.items.find((y) => y.id === id);
            if (!x || !this._shPts(x)) return;
            const n = q || Number(document.getElementById('shQ')?.textContent) || 1, c = this._shCart();
            c[id] = Math.min(20, (Number(c[id]) || 0) + n);
            this._shCartSave(c);
            if (btn) { btn.classList.remove('pop'); void btn.offsetWidth; btn.classList.add('pop'); }
            this.showToast('انضاف للسلة');
        },

        shCartOpen(step) {
            const s = this._sh;
            this.shClose();
            s.step = step || 'cart';
            const el = document.createElement('div');
            el.id = 'shSheet'; el.className = 'sh-sheet';
            el.innerHTML = '<div class="sh-panel sh-cart" id="shCartBox" role="dialog" aria-label="السلة"></div>';
            el.addEventListener('click', (e) => { if (e.target === el) this.shClose(); });
            document.body.appendChild(el);
            document.body.classList.add('sh-open');
            requestAnimationFrame(() => el.classList.add('in'));
            this._shCartRender();
        },

        _shCartRender() {
            const s = this._sh, box = document.getElementById('shCartBox');
            if (!box) return;
            const lines = this._shLines(), totalD = lines.reduce((a, l) => a + Number(l.x.pd) * l.q, 0), totalP = lines.reduce((a, l) => a + this._shPts(l.x) * l.q, 0);
            const head = (t, back) => `<div class="sh-ch">${back ? `<button class="sh-cx" onclick="app._shStep(${jsArg(back)})" aria-label="رجوع"><i data-lucide="chevron-right"></i></button>` : ''}<b>${t}</b><button class="sh-cx" onclick="app.shClose()" aria-label="سد"><i data-lucide="x"></i></button></div>`;
            let h = '';
            if (s.step === 'done') {
                h = head('تم الطلب') + `<div class="sh-ok"><span><i data-lucide="circle-check"></i></span><b>وصل طلبك</b><p>رقم الطلب ${esc(s.lastOrder || '')}. راح نتواصل وياك على رقمك حتى نأكد التوصيل.</p>
                    <button class="sh-buy" onclick="app.shOrdersOpen()">شوف طلباتي</button></div>`;
            } else if (s.step === 'form') {
                const u = this.currentUser || {}, d = s.form || {};
                const govs = ['بغداد', 'البصرة', 'نينوى', 'أربيل', 'السليمانية', 'دهوك', 'حلبجة', 'كركوك', 'الأنبار', 'صلاح الدين', 'ديالى', 'بابل', 'كربلاء', 'النجف', 'واسط', 'القادسية', 'ذي قار', 'ميسان', 'المثنى'];
                const gov = d.gov || this._myGov() || '', pts = Number(u.points) || 0;
                const premium = !!this.premActive?.();
                const canPts = premium && totalP > 0 && pts >= totalP;
                const pay = d.pay || 'cash';
                h = head('معلومات التوصيل', 'cart') + `<div class="sh-form">
                    <label>الاسم</label><input id="shfName" maxlength="60" value="${esc(d.name || u.fullName || '')}" placeholder="اسمك الكامل">
                    <label>رقم الهاتف</label><input id="shfPhone" type="tel" dir="ltr" maxlength="16" inputmode="tel" value="${esc(d.phone || u.phone || '')}" placeholder="07XXXXXXXXX">
                    <label>المحافظة</label><select id="shfGov"><option value="">اختار محافظتك</option>${govs.map((g) => `<option ${g === gov ? 'selected' : ''}>${esc(g)}</option>`).join('')}</select>
                    <label>العنوان</label><textarea id="shfAddr" rows="2" maxlength="300" placeholder="المنطقة، أقرب نقطة دالة">${esc(d.addr || '')}</textarea>
                    <label>ملاحظة (اختياري)</label><input id="shfNote" maxlength="300" value="${esc(d.note || '')}" placeholder="مثلاً: اتصل قبل ما توصل">
                    <label>طريقة الدفع</label>
                    <div class="sh-pay">
                        <button class="${pay === 'points' ? 'on' : ''}" ${canPts ? '' : 'disabled'} onclick="app._shPay('points')"><i data-lucide="star"></i><b>${fmt(totalP)} نقطة</b><small>${!premium ? 'للمشتركين في Premium فقط' : canPts ? 'رصيدك ' + fmt(pts) : 'نقاطك ' + fmt(pts) + ' ما تكفي'}</small></button>
                        <button class="${pay === 'cash' ? 'on' : ''}" onclick="app._shPay('cash')"><i data-lucide="banknote"></i><b>${fmt(totalD)} د.ع</b><small>نقداً عند الاستلام</small></button>
                    </div>
                    <button class="sh-buy" id="shSend" ${(pay === 'points' && !canPts) || s.sending ? 'disabled' : ''} onclick="app.shOrder()"><i data-lucide="send"></i>أرسل الطلب</button>
                </div>`;
                s.form = Object.assign({}, d, { pay });
            } else {
                h = head('السلة') + (lines.length ? `<div class="sh-lines">${lines.map((l) => `<div class="sh-line">
                        <img src="${esc(imgSrc(l.x.img))}" alt="">
                        <div class="sh-line-b"><b dir="auto">${esc(l.x.n)}</b><small>${fmt(l.x.pd)} د.ع · ${fmt(this._shPts(l.x))} نقطة</small>
                            <div class="sh-qty sm"><button onclick="app.shLine(${jsArg(l.id)}, 1)" aria-label="زيد"><i data-lucide="plus"></i></button><b>${l.q}</b><button onclick="app.shLine(${jsArg(l.id)}, -1)" aria-label="نقّص"><i data-lucide="${l.q > 1 ? 'minus' : 'trash-2'}"></i></button></div></div>
                    </div>`).join('')}</div>
                    <div class="sh-total"><span>المجموع</span><b>${fmt(totalD)} د.ع</b><small>أو ${fmt(totalP)} نقطة</small></div>
                    <button class="sh-buy" onclick="app._shCheckout()"><i data-lucide="check"></i>إكمال الطلب</button>`
                    : `<div class="sh-ok"><span class="muted"><i data-lucide="shopping-cart"></i></span><b>السلة فارغة</b><p>ضيف منتجات من المتجر وارجع هنا.</p></div>`)
                    + `<button class="sh-link" onclick="app.shOrdersOpen()">طلباتي السابقة</button>`;
            }
            box.innerHTML = h;
            lucide.createIcons();
        },
        _shStep(st) { this._shKeepForm(); this._sh.step = st; this._shCartRender(); },
        shLine(id, d) {
            const c = this._shCart();
            const q = (Number(c[id]) || 0) + d;
            if (q <= 0) delete c[id]; else c[id] = Math.min(20, q);
            this._shCartSave(c);
            this._shCartRender();
        },
        _shCheckout() {
            if (!this.isLoggedIn || !this.authUid) { this.shClose(); this.showToast('سجّل دخولك حتى تطلب'); this.goToAuth('login'); return; }
            this._sh.step = 'form';
            this._shCartRender();
        },
        _shKeepForm() {
            const s = this._sh, v = (id) => (document.getElementById(id) || {}).value;
            if (!document.getElementById('shfName')) return;
            s.form = Object.assign({}, s.form, { name: v('shfName'), phone: v('shfPhone'), gov: v('shfGov'), addr: v('shfAddr'), note: v('shfNote') });
        },
        _shPay(p) { if (this._sh.sending || (p === 'points' && !this.premActive?.())) return; this._shKeepForm(); this._sh.form.pay = p; this._shCartRender(); },

        async shOrder() {
            const s = this._sh;
            if (!this.authUid || s.sending) return;
            this._shKeepForm();
            const f = s.form || {}, lines = this._shLines();
            const name = String(f.name || '').trim(), phone = String(f.phone || '').replace(/[\s-]/g, ''), addr = String(f.addr || '').trim();
            if (!lines.length) { this._sh.step = 'cart'; this._shCartRender(); return; }
            if (!name) return this.showToast('اكتب اسمك');
            if (!PHONE.test(phone)) return this.showToast('رقم الهاتف مو صحيح، اكتبه مثل 07701234567');
            if (!f.gov) return this.showToast('اختار محافظتك');
            if (addr.length < 5) return this.showToast('اكتب عنوانك بالتفصيل');
            const btn = document.getElementById('shSend');
            if (btn) btn.disabled = true;
            s.sending = true;
            const items = {};
            lines.forEach((l) => { items[l.id] = { n: String(l.x.n).slice(0, 80), q: l.q, pd: Number(l.x.pd), pp: this._shPts(l.x) }; });
            const totalD = lines.reduce((a, l) => a + Number(l.x.pd) * l.q, 0), totalP = lines.reduce((a, l) => a + this._shPts(l.x) * l.q, 0);
            const id = 'o' + Date.now().toString(36) + Math.random().toString(36).slice(2, 5);
            const { serverTimestamp } = window.firebaseDbHelpers;
            const order = { u: this.authUid, name: name.slice(0, 60), phone, gov: f.gov, addr: addr.slice(0, 300), items, totalD, totalP, rate: s.rate || RATE, pay: f.pay === 'points' ? 'points' : 'cash', st: 'new', at: serverTimestamp() };
            if (f.note && String(f.note).trim()) order.note = String(f.note).trim().slice(0, 300);
            const extra = { ['shopOrders/' + id]: order, ['shopMine/' + this.authUid + '/' + id]: true };
            try {
                if (order.pay === 'points') {
                    const { ref, get } = window.firebaseDbHelpers;
                    const membership = (await get(ref(window.firebaseDb, 'premium/' + order.u))).val();
                    const active = membership && (typeof membership.until === 'number'
                        ? membership.until > Date.now() : membership.until == null && typeof membership.at === 'number');
                    if (this.authUid !== order.u || !active) {
                        this.showToast('الدفع بالنقاط يحتاج اشتراك Premium فعّال');
                        return;
                    }
                    const np = await this.addPointsAtomic(-totalP, { reject: true, spend: 's:' + id, extra });
                    if (np === null) throw new Error('points');
                    if (this.currentUser) this.currentUser.points = np;
                } else {
                    const { ref, update } = window.firebaseDbHelpers;
                    await update(ref(window.firebaseDb), extra);
                }
                if (this.currentUser && !this.currentUser.phone) this.currentUser.phone = phone;
                this._shCartSave({});
                s.lastOrder = id.slice(-6).toUpperCase();
                s.form = Object.assign({}, f, { note: '', pay: 'cash' });
                s.step = 'done';
                this._shCartRender();
            } catch (e) {
                console.warn('Order failed:', e);
                this.showToast(e.message === 'points' ? 'نقاطك ما تكفي، اختار الدفع عند الاستلام' : 'ما وصل الطلب، تأكد من النت وحاول مرة ثانية');
            } finally {
                s.sending = false;
                if (btn) btn.disabled = false;
            }
        },

        // ---------- my orders ----------
        async shOrdersOpen() {
            if (!this.isLoggedIn || !this.authUid) { this.showToast('سجّل دخولك حتى تشوف طلباتك'); this.goToAuth('login'); return; }
            if (!document.getElementById('shCartBox')) this.shCartOpen('orders');
            this._sh.step = 'orders';
            const box = document.getElementById('shCartBox');
            const head = `<div class="sh-ch"><button class="sh-cx" onclick="app._shStep('cart')" aria-label="رجوع"><i data-lucide="chevron-right"></i></button><b>طلباتي</b><button class="sh-cx" onclick="app.shClose()" aria-label="سد"><i data-lucide="x"></i></button></div>`;
            box.innerHTML = head + '<div class="sh-load one"><i></i></div>';
            let list = [];
            try {
                const { ref, get } = window.firebaseDbHelpers;
                const ids = Object.keys((await get(ref(window.firebaseDb, 'shopMine/' + this.authUid))).val() || {}).sort().reverse().slice(0, 30);
                list = (await Promise.all(ids.map((id) => get(ref(window.firebaseDb, 'shopOrders/' + id)).then((sn) => (sn.exists() ? Object.assign({ id }, sn.val()) : null)).catch(() => null)))).filter(Boolean);
            } catch (e) {}
            if (!document.getElementById('shCartBox') || this._sh.step !== 'orders') return;
            box.innerHTML = head + (list.length ? `<div class="sh-orders">${list.sort((a, b) => (b.at || 0) - (a.at || 0)).map((o) => {
                const st = ST[o.st] || ST.new, items = Object.values(o.items || {});
                return `<div class="sh-order st-${esc(o.st)}"><div class="sh-order-h"><b>#${esc(o.id.slice(-6).toUpperCase())}</b><span><i data-lucide="${st[1]}"></i>${st[0]}</span></div>
                    <p>${items.map((i) => esc(i.n) + ' ×' + (Number(i.q) || 1)).join('، ')}</p>
                    <small>${o.pay === 'points' ? fmt(o.totalP) + ' نقطة' : fmt(o.totalD) + ' د.ع عند الاستلام'} · ${new Date(o.at || 0).toLocaleDateString('ar-IQ')}</small></div>`;
            }).join('')}</div>` : `<div class="sh-ok"><span class="muted"><i data-lucide="package"></i></span><b>ماكو طلبات بعد</b></div>`);
            lucide.createIcons();
        },

        // ---------- the two tabs: مبادرات (initiatives) and المتجر ----------
        shTab(t) {
            const s = this._sh;
            if (!s) return;
            s.tab = t === 'ini' || t === 'rw' ? t : 'shop';
            try { localStorage.setItem('shTab', s.tab); } catch (e) {}
            this.shClose();
            this._shTabs();
            this._shRender();
            window.scrollTo({ top: 0 });
        },
        _shTabs() {
            const s = this._sh, ini = s && s.tab === 'ini', rw = s && s.tab === 'rw';
            const a = document.getElementById('shTabIni'), b = document.getElementById('shTabShop'), c = document.getElementById('shTabRw');
            if (!a || !b) return;
            a.classList.toggle('on', ini); b.classList.toggle('on', !ini && !rw);
            a.setAttribute('aria-selected', String(ini)); b.setAttribute('aria-selected', String(!ini && !rw));
            if (c) { c.classList.toggle('on', rw); c.setAttribute('aria-selected', String(rw)); }
            const open = (s.inits || []).filter((x) => !this._iniOver(x) && (!this.isLoggedIn || this._iniLeft(x) > 0)).length, n = document.getElementById('shIniN');
            if (n) { n.textContent = open; n.classList.toggle('hidden', !open); }
            document.querySelector('#storeView .sh-search')?.classList.toggle('hidden', ini || rw);
            if (ini || rw) document.getElementById('shCats')?.classList.add('hidden');
            const t = document.querySelector('#storeView .sh-title b');
            if (t) t.textContent = ini ? 'المبادرات' : rw ? 'الجوائز' : 'المتجر';
            if (ini) this._iniJoinsListen();
        },

        // who joined (signed-in students only can read it)
        _iniJoinsListen() {
            const s = this._sh;
            if (s.offJ || !window.firebaseDb || !this.isLoggedIn || !this.authUid) return;
            const { ref, onValue } = window.firebaseDbHelpers;
            // my own channel check (to skip the check screen for a student already found in the channel)
            if (!s.offMine) s.offMine = onValue(ref(window.firebaseDb, 'tgMember/' + this.authUid), (snap) => { s.tgMine = snap.val(); }, () => {});
            s.offJ = onValue(ref(window.firebaseDb, 'shopInitJoin'), (snap) => {
                s.joins = snap.val() || {};
                this._iniReqWatch();
                if (this.currentView === 'storeView' && s.tab === 'ini') this._iniRender();
                if (s.open && s.open.startsWith('ini:')) this._iniSheetFoot(s.open.slice(4));
            }, () => { s.offJ = null; });
        },
        _iniOver(x) { return Number(x.end) > 0 && Number(x.end) <= Date.now(); },
        _iniCount(id) { return Object.keys((this._sh.joins || {})[id] || {}).length; },
        _iniMine(id) { return !!(this.authUid && ((this._sh.joins || {})[id] || {})[this.authUid]); },
        _iniWhen(x) {
            if (!(Number(x.end) > 0)) return '';
            if (this._iniOver(x)) return 'خلصت';
            const days = Math.ceil((Number(x.end) - Date.now()) / 86400000);
            return days <= 1 ? 'آخر يوم' : 'باقي ' + days + ' يوم';
        },

        // free things: how many are left (goal = how many the admin gives away), and my own request
        _iniLeft(x) { const g = Number(x.goal) || 0; return g ? Math.max(0, g - this._iniCount(x.id)) : Infinity; },
        _iniReqWatch() {
            const s = this._sh;
            if (!window.firebaseDb || !this.authUid) return;
            const { ref, onValue } = window.firebaseDbHelpers;
            s.reqOff = s.reqOff || {}; s.req = s.req || {};
            Object.keys(s.joins || {}).forEach((id) => {
                if (!this._iniMine(id) || s.reqOff[id]) return;
                s.reqOff[id] = onValue(ref(window.firebaseDb, 'shopInitReq/' + id + '/' + this.authUid), (snap) => {
                    s.req[id] = snap.val();
                    if (this.currentView === 'storeView' && s.tab === 'ini') this._iniRender();
                    if (s.open === 'ini:' + id) this._iniSheetFoot(id);
                }, () => {});
            });
        },
        // the queue number: requests for this giveaway asked before mine that the panel has not taken out yet (on the way,
        // delivered, refused: shopInitJoin/{id}/{uid}/s), mine included. 0 when mine is no longer waiting.
        _iniPos(id) {
            const s = this._sh, r = (s.req || {})[id], j = (s.joins || {})[id] || {}, me = j[this.authUid];
            if (!r || !me || !/^(new|processing|approved)$/.test(r.st || 'new') || me.s) return 0;
            const at = Number(me.at) || 0;
            let n = 0;
            Object.keys(j).forEach((u) => { const x = j[u]; if (!x || x.s) return; const t = Number(x.at) || 0; if (t < at || (t === at && u <= this.authUid)) n++; });
            return n;
        },
        _iniPosBox(id, big) {
            const n = this._iniPos(id);
            if (!n) return '';
            return big ? `<div class="ini-pos"><span><small>دورك</small><b>${fmt(n)}</b></span><p>${n === 1 ? '<b>انت الأول بالدور!</b> طلبك هو الجاي.' : `قدامك <b>${fmt(n - 1)}</b> ${n - 1 === 1 ? 'طلب' : 'طلبات'}.`}<br><small>الطلبات تطلع بالدور حسب وكت الطلب، والرقم ينزل وحده كل ما يطلع طلب.</small></p></div>`
                : `<em class="ini-pos-s">دورك ${fmt(n)}</em>`;
        },
        _iniStatus(id) {
            const r = (this._sh.req || {})[id], st = r && r.st;
            return ({ new: ['وصلنا طلبك، نجهزه إلك', 'clock', ''], processing: ['طلبك قيد المعالجة', 'loader', ''], approved: ['تمت الموافقة على طلبك', 'badge-check', 'ok'],
                sent: ['طلبك بالطريق إلك', 'truck', 'go'], done: ['وصلك الطلب، بالعافية', 'circle-check', 'ok'], rejected: ['انرفض طلبك', 'circle-x', 'no'], cancel: ['انلغى طلبك', 'circle-x', 'no'] })[st] || ['وصلنا طلبك، نجهزه إلك', 'clock', ''];
        },
        // the admin's message after asking (panel: shop/initNote), shown while the request is still on its way
        _iniNote() {
            const t = String((this._sh && this._sh.note) || '').trim();
            return t || 'بسبب كثرة الطلبات على الأشياء المجانية، شي طبيعي يتأخر طلبك كم يوم. راح نوصله إلك إن شاء الله.';
        },
        _iniNoteBox(r) {
            if (r && /^(done|rejected|cancel)$/.test(r.st || '')) return '';
            return `<p class="ini-wait-note"><i data-lucide="hourglass"></i><span>${esc(this._iniNote())}</span></p>`;
        },

        _iniRender() {
            const s = this._sh, body = document.getElementById('shBody');
            if (!body) return;
            const sub = document.getElementById('shSub');
            if (!s.nl) { if (sub) sub.textContent = ''; body.innerHTML = '<div class="ini-load"><i></i><i></i></div>'; return; }
            if (sub) sub.textContent = s.inits.length ? 'أشياء مجانية توصلك لباب البيت' : '';
            if (!s.inits.length) {
                body.innerHTML = `<div class="sh-empty"><span class="ini-ic"><i data-lucide="gift"></i></span><b>ماكو مبادرات هسه</b><p>أول ما ننزل شي مجاني راح تشوفه هنا وتكدر تطلبه.</p></div>` + this._donLine();
                lucide.createIcons();
                return;
            }
            const live = s.inits.filter((x) => !this._iniOver(x)), done = s.inits.filter((x) => this._iniOver(x));
            body.innerHTML = this._iniLiveBox() + this._donLine() + this._iniHowBox() + this._iniMineBox() + `<div class="ini-list">${live.map((x) => this._iniCard(x)).join('')}</div>` +
                (done.length ? `<div class="sh-sec-h ini-done-h"><b>مبادرات خلصت</b></div><div class="ini-list">${done.map((x) => this._iniCard(x)).join('')}</div>` : '');
            lucide.createIcons();
            this._iniLiveTick();
        },

        // ---------- donations: handouts / books, or money sent to the numbers the admin set (shop/donCfg) ----------
        _donKinds() {
            const c = (this._sh && this._sh.don) || {}, pay = Object.values(c.pay || {}).filter((x) => x && x.n && x.v);
            return { books: c.books !== false, money: c.money === true && pay.length > 0, pay };
        },
        _donLine() {
            const k = this._donKinds();
            if (!k.books && !k.money) return '';
            const t = k.books && k.money ? 'تريد تتبرع بملازم، كتب أو مبلغ؟' : k.books ? 'تريد تتبرع بملازم أو كتب؟' : 'تريد تتبرع بمبلغ؟';
            return `<button class="dn-line" onclick="app.donOpen()"><span class="dn-ic">💚</span><span class="dn-t">${t}</span><span class="dn-go">تبرّع<i data-lucide="chevron-left"></i></span></button>`;
        },
        async donOpen() {
            if (!this.isLoggedIn || !this.authUid) { this.showToast('سجّل دخولك حتى تتبرع'); this.goToAuth('login'); return; }
            const k = this._donKinds();
            let mine = [];
            try { const { ref, get } = window.firebaseDbHelpers, v = (await get(ref(window.firebaseDb, 'donations/' + this.authUid))).val() || {}; mine = Object.keys(v).map((id) => Object.assign({ id }, v[id])).sort((a, b) => (Number(b.at) || 0) - (Number(a.at) || 0)); } catch (e) {}
            this._donMine = mine;
            if (!mine.length && !(k.books && k.money)) return k.books ? this.donBooks() : this.donMoney();
            const ST = { new: ['وصلنا، ننتظر نراجعه', '#B45309'], got: ['استلمناه، شكراً إلك 💚', '#047857'], done: ['وصل لطالب يحتاجه 💚', '#047857'], rejected: ['انلغى', '#B91C1C'] };
            this._iniSheet('don', `<div class="sh-ch"><span></span><b>شلون تريد تتبرع؟</b><button class="sh-cx" onclick="app.shClose()" aria-label="سد"><i data-lucide="x"></i></button></div>
                <div class="dn-p">
                    ${k.books ? `<button class="dn-opt" onclick="app.donBooks()"><span style="background:#D1FAE5">📚</span><div><b>تبرع ملازم وكتب</b><small>ملازم أو كتب مستعملة أو جديدة. نجي ناخذها منك أو تسلّمها، وتوصل لطالب يحتاجها.</small></div></button>` : ''}
                    ${k.money ? `<button class="dn-opt" onclick="app.donMoney()"><span style="background:#E0F2FE">💵</span><div><b>تبرع بمبلغ</b><small>أي مبلغ يساعدنا نطبع ملازم ونوصل أشياء مجانية للطلاب.</small></div></button>` : ''}
                    ${mine.length ? `<div class="dn-sub">تبرعاتي</div>${mine.slice(0, 8).map((x) => { const st = ST[x.st] || ST.new; return `<div class="dn-mine"><span>${x.k === 'money' ? '💵' : '📚'}</span><div><b>${x.k === 'money' ? esc(fmt(x.amt)) + ' د.ع' : esc(x.d || 'ملازم وكتب')}</b><small style="color:${st[1]}">${st[0]}</small>${x.msg ? `<p>${esc(x.msg)}</p>` : ''}</div>${x.st === 'new' ? `<button onclick="app.donCancel('${x.id}')">إلغاء</button>` : ''}</div>`; }).join('')}` : ''}
                </div>`);
        },
        _donChips(g, opts, cur) { return `<div class="dn-chips" data-g="${g}">${opts.map(([v, t]) => `<button type="button" class="${v === cur ? 'on' : ''}" data-v="${v}" onclick="app._donChip(this)">${t}</button>`).join('')}</div>`; },
        _donChip(b) { b.parentNode.querySelectorAll('button').forEach((x) => x.classList.toggle('on', x === b)); const c = b.closest('.dn-p'); if (b.parentNode.dataset.g === 'amt' && c) { const o = c.querySelector('#dnAmtO'); if (o) o.hidden = b.dataset.v !== 'o'; } },
        _donPick(g) { const b = document.querySelector('.dn-chips[data-g="' + g + '"] button.on'); return b ? b.dataset.v : ''; },
        _donAddr() { let d = {}; try { d = JSON.parse(localStorage.getItem('iniAddr') || '{}') || {}; } catch (e) {} const u = this.currentUser || {}; return { gov: d.gov || u.governorate || '', phone: this._iniPhoneFmt(d.phone || u.phone || '') }; },
        donBooks() {
            const a = this._donAddr(), govs = ['بغداد', 'البصرة', 'نينوى', 'أربيل', 'السليمانية', 'دهوك', 'حلبجة', 'كركوك', 'الأنبار', 'صلاح الدين', 'ديالى', 'بابل', 'كربلاء', 'النجف', 'واسط', 'القادسية', 'ذي قار', 'ميسان', 'المثنى'];
            this._iniSheet('don', `<div class="sh-ch"><button class="sh-cx" onclick="app.donOpen()" aria-label="رجوع"><i data-lucide="chevron-right"></i></button><b>📚 تبرع ملازم وكتب</b><button class="sh-cx" onclick="app.shClose()" aria-label="سد"><i data-lucide="x"></i></button></div>
                <div class="dn-p">
                    <div class="dn-f"><span>شنو تتبرع؟</span>${this._donChips('what', [['m', 'ملازم'], ['b', 'كتب'], ['mb', 'الاثنين']], 'm')}</div>
                    <div class="dn-f"><span>المرحلة</span>${this._donChips('stage', [['السادس العلمي', 'السادس العلمي'], ['السادس الأدبي', 'السادس الأدبي'], ['غيرها', 'غيرها']], 'السادس العلمي')}</div>
                    <label class="dn-f"><span>شنو هي بالضبط؟ (المواد، كم وحدة)</span><input id="dnD" maxlength="300" placeholder="مثلاً: ملزمة فيزياء + كيمياء، 3 كتب"></label>
                    <div class="dn-f"><span>حالتها</span>${this._donChips('cond', [['new', 'جديدة'], ['used', 'مستعملة ونظيفة'], ['written', 'بيها كتابة']], 'used')}</div>
                    <label class="dn-f"><span>المحافظة</span><select id="dnGov"><option value="">اختار محافظتك</option>${govs.map((g) => `<option ${g === a.gov ? 'selected' : ''}>${esc(g)}</option>`).join('')}</select></label>
                    <label class="dn-f"><span>رقم الهاتف</span><input id="dnPh" type="tel" dir="ltr" inputmode="tel" maxlength="20" value="${esc(a.phone)}" placeholder="07XX XXX XXXX"></label>
                    <div class="dn-f"><span>شلون توصلنا؟</span>${this._donChips('how', [['pick', 'تعالوا خذوها مني'], ['drop', 'أسلّمها بنفسي']], 'pick')}</div>
                    <button class="dn-send" id="dnSend" onclick="app.donSend('book')">إرسال التبرع 💚</button>
                    <p class="dn-note">نتواصل وياك على رقمك حتى نرتب الاستلام.</p>
                </div>`);
        },
        donMoney() {
            const a = this._donAddr(), k = this._donKinds(), u = this.currentUser || {};
            this._donImg = '';
            this._iniSheet('don', `<div class="sh-ch"><button class="sh-cx" onclick="app.donOpen()" aria-label="رجوع"><i data-lucide="chevron-right"></i></button><b>💵 تبرع بمبلغ</b><button class="sh-cx" onclick="app.shClose()" aria-label="سد"><i data-lucide="x"></i></button></div>
                <div class="dn-p">
                    <div class="dn-f"><span>المبلغ (دينار)</span>${this._donChips('amt', [['5000', '5,000'], ['10000', '10,000'], ['25000', '25,000'], ['50000', '50,000'], ['o', 'مبلغ ثاني']], '10000')}<input id="dnAmtO" hidden inputmode="numeric" dir="ltr" maxlength="12" placeholder="اكتب المبلغ"></div>
                    <div class="dn-f"><span>حوّل على وحدة من هذني</span></div>
                    ${k.pay.map((x, i) => `<div class="dn-pay"><b>${esc(x.n)}</b><code>${esc(x.v)}</code><button type="button" onclick="app._donCopy(${i})">نسخ</button></div>`).join('')}
                    <div class="dn-f"><span>حوّلت على</span>${this._donChips('pay', k.pay.map((x) => [x.n, x.n]), k.pay[0] ? k.pay[0].n : '')}</div>
                    <label class="dn-f"><span>اسمك</span><input id="dnN" maxlength="60" value="${esc(u.fullName || '')}"></label>
                    <label class="dn-chk"><input type="checkbox" id="dnAnon"><span>اخفي اسمي (فاعل خير)</span></label>
                    <label class="dn-f"><span>رقم الهاتف</span><input id="dnPh" type="tel" dir="ltr" inputmode="tel" maxlength="20" value="${esc(a.phone)}" placeholder="07XX XXX XXXX"></label>
                    <label class="dn-f"><span>صورة الحوالة (اختياري)</span><input type="file" accept="image/*" onchange="app._donPic(this)"><small id="dnPicS" class="dn-note"></small></label>
                    <button class="dn-send" id="dnSend" onclick="app.donSend('money')">حوّلت المبلغ ✅</button>
                    <p class="dn-note">نأكد وصول المبلغ ونشكرك برسالة.</p>
                </div>`);
        },
        async _donCopy(i) { const x = this._donKinds().pay[i]; if (!x) return; try { await navigator.clipboard.writeText(String(x.v)); this.showToast('انسخ الرقم'); } catch (e) { this.showToast(String(x.v)); } },
        // the transfer's screenshot, made small (a JPEG under ~200 KB)
        _donPic(inp) {
            const f = inp.files && inp.files[0], st = document.getElementById('dnPicS');
            this._donImg = '';
            if (!f || !/^image\//.test(f.type)) return;
            const url = URL.createObjectURL(f), im = new Image();
            im.onload = () => {
                try {
                    let m = 1100, q = 0.72, out = '';
                    for (let i = 0; i < 6; i++) { const r = Math.min(1, m / Math.max(im.width, im.height)), c = document.createElement('canvas'); c.width = Math.round(im.width * r); c.height = Math.round(im.height * r); c.getContext('2d').drawImage(im, 0, 0, c.width, c.height); out = c.toDataURL('image/jpeg', q); if (out.length < 260000) break; m -= 180; q -= 0.08; }
                    this._donImg = out.length < 290000 ? out : '';
                    if (st) st.textContent = this._donImg ? '✓ انضافت الصورة' : 'الصورة كبيرة، جرّب لقطة شاشة';
                } catch (e) { if (st) st.textContent = 'ما كدرت أقرا الصورة'; }
                URL.revokeObjectURL(url);
            };
            im.onerror = () => { if (st) st.textContent = 'ما كدرت أقرا الصورة'; URL.revokeObjectURL(url); };
            im.src = url;
        },
        async donSend(kind) {
            if (this._donBusy || !this.authUid) return;
            const v = (id) => String((document.getElementById(id) || {}).value || '').trim(), phone = this._iniPhone(v('dnPh'));
            if (!/^07\d{9}$/.test(phone)) return this.showToast('رقم الهاتف لازم يكون 11 رقم ويبدي بـ 07');
            const { ref, set, serverTimestamp } = window.firebaseDbHelpers;
            let rec;
            if (kind === 'book') {
                const gov = v('dnGov'), d = v('dnD');
                if (d.length < 3) return this.showToast('اكتب شنو تتبرع بالضبط');
                if (!gov) return this.showToast('اختار محافظتك');
                rec = { at: serverTimestamp(), k: 'book', n: String((this.currentUser && this.currentUser.fullName) || 'طالب').slice(0, 60), phone, gov, what: this._donPick('what') || 'm', stage: (this._donPick('stage') || '').slice(0, 30), d: d.slice(0, 300), cond: this._donPick('cond') || 'used', how: this._donPick('how') || 'pick', st: 'new' };
                try { const o = JSON.parse(localStorage.getItem('iniAddr') || '{}') || {}; localStorage.setItem('iniAddr', JSON.stringify(Object.assign(o, { gov, phone }))); } catch (e) {}
            } else {
                const pk = this._donPick('amt'), amt = pk === 'o' ? Number(this._iniDigits(v('dnAmtO'))) : Number(pk);
                if (!(amt >= 250)) return this.showToast('اكتب المبلغ');
                const anon = !!(document.getElementById('dnAnon') || {}).checked, n = anon ? 'فاعل خير' : (v('dnN') || 'فاعل خير');
                rec = { at: serverTimestamp(), k: 'money', n: n.slice(0, 60), phone, amt: Math.min(100000000, Math.round(amt)), pay: (this._donPick('pay') || '').slice(0, 30), st: 'new' };
                if (this._donImg) rec.img = this._donImg;
            }
            this._donBusy = true;
            const b = document.getElementById('dnSend'); if (b) { b.disabled = true; b.textContent = 'جاي يرسل...'; }
            const id = Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
            try {
                await set(ref(window.firebaseDb, 'donations/' + this.authUid + '/' + id), rec);
                this._donBusy = false;
                try { navigator.vibrate && navigator.vibrate([30, 60, 40]); } catch (e) {}
                this._iniSheet('don', `<div class="dn-p dn-yay"><span>💚</span><h2>شكراً إلك!</h2><p>${kind === 'book' ? 'وصلنا تبرعك. راح نتواصل وياك على رقمك حتى نرتب الاستلام، وتوصل لطالب يحتاجها.' : 'وصلنا خبرك. نأكد وصول المبلغ ونشكرك برسالة.'}</p><button class="dn-send" onclick="app.shClose()">تمام</button></div>`);
            } catch (e) {
                this._donBusy = false;
                if (b) { b.disabled = false; b.textContent = kind === 'book' ? 'إرسال التبرع 💚' : 'حوّلت المبلغ ✅'; }
                this.showToast(/permission|denied/i.test(String(e && (e.code || e.message))) ? 'التبرع متوقف هسه' : 'ما وصل، تأكد من النت وحاول');
            }
        },
        async donCancel(id) {
            if (!(await this.ask({ icon: 'undo-2', title: 'تلغي هذا التبرع؟', ok: 'الغيه', cancel: 'خليه' }))) return;
            const { ref, set } = window.firebaseDbHelpers;
            try { await set(ref(window.firebaseDb, 'donations/' + this.authUid + '/' + id), null); this.showToast('انلغى'); this.donOpen(); } catch (e) { this.showToast('ما صار، حاول مرة ثانية'); }
        },

        // ---------- transparency: the real numbers, live ----------
        // asked = the requests (live from the public marks, or the panel's numbers), delivered / on the way = kept by the panel
        _iniNums() {
            const s = this._sh, st = s.stats || {}, joins = s.joins || {};
            let asked = 0, done = 0, prog = 0, hour = 0, today = 0;
            const now = Date.now(), d0 = new Date(); d0.setHours(0, 0, 0, 0);
            (s.inits || []).forEach((x) => {
                const j = joins[x.id] || {}, n = Object.keys(j).length, k = st[x.id] || {}, e = (s.extra || {})[x.id] || {};
                // in the app + outside it (requests and deliveries by WhatsApp or by hand, added in the panel)
                asked += Math.max(n, Number(k.n) || 0) + (Number(e.n) || 0); done += (Number(k.done) || 0) + (Number(e.done) || 0); prog += (Number(k.prog) || 0) + (Number(e.prog) || 0);
                Object.values(j).forEach((v) => { const at = Number(v && v.at) || 0; if (at > now - 3600000) hour++; if (at >= d0.getTime()) today++; });
            });
            return { asked, done, prog, hour, today };
        },
        _iniFeed() {
            const s = this._sh, joins = s.joins || {}, list = [];
            (s.inits || []).forEach((x) => Object.values(joins[x.id] || {}).forEach((v) => { if (v && Number(v.at)) list.push({ at: Number(v.at), g: v.g || '', t: x.t }); }));
            return list.sort((a, b) => b.at - a.at).slice(0, 8);
        },
        _iniAgo(t) {
            const m = Math.max(0, Math.round((Date.now() - t) / 60000));
            return m < 1 ? 'هسه' : m < 60 ? 'قبل ' + m + ' دقيقة' : m < 1440 ? 'قبل ' + Math.round(m / 60) + ' ساعة' : 'قبل ' + Math.round(m / 1440) + ' يوم';
        },
        _iniLiveBox() {
            const n = this._iniNums(), feed = this._iniFeed();
            if (!n.asked && !n.done) return '';
            const cell = (v, l, ic, cls) => `<div class="ilv-c ${cls}"><i data-lucide="${ic}"></i><b data-to="${v}">${fmt(v)}</b><small>${l}</small></div>`;
            return `<section class="ilv"><div class="ilv-h"><b><i data-lucide="shield-check"></i>الأرقام الحقيقية</b>${this.isLoggedIn ? `<small class="ilv-today">اليوم <b>${fmt(n.today)}</b> · آخر ساعة <b>${fmt(n.hour)}</b></small>` : ''}<span class="ilv-live"><i></i>مباشر</span></div>
                <div class="ilv-g">${cell(n.asked, 'طلب', 'users', 'a')}${cell(n.done, 'وصل لأصحابه', 'package-check', 'b')}${cell(n.prog, 'بالطريق والتجهيز', 'truck', 'c')}</div>
                ${feed.length ? `<div class="ilv-feed" id="ilvFeed">${feed.map((f, i) => `<div class="ilv-f${i ? '' : ' on'}" data-at="${f.at}"><i data-lucide="sparkles"></i><span>طالب ${f.g ? 'من <b>' + esc(f.g) + '</b>' : ''} طلب ${esc(f.t)}</span><small>${this._iniAgo(f.at)}</small></div>`).join('')}</div>` : ''}
            </section>`;
        },
        // why a request can take some days: folded into one line, opens on a tap (the admin's message is added to it)
        _iniHowBox() {
            const note = String((this._sh && this._sh.note) || '').trim();
            return `<details class="ini-how"><summary><i data-lucide="info"></i><span>ليش ممكن يتأخر طلبك؟</span><i data-lucide="chevron-down" class="cv"></i></summary>
                <div><p>كل يوم يطلّع فريقنا الطلبات حسب قدرته: مرات 50 طلب، مرات 60، ومرات 100. الطلبات تمشي بالدور حسب وكت الطلب، فطبيعي ياخذ طلبك كم يوم حتى يوصل.</p>${note ? `<p class="n">${esc(note)}</p>` : ''}</div></details>`;
        },
        // numbers count up once, the live list turns every 3 s and its times stay fresh
        _iniLiveTick() {
            this._ilvSeen = this._ilvSeen || {};
            document.querySelectorAll('.ilv-c b[data-to]').forEach((b) => {
                const to = Number(b.dataset.to) || 0, key = b.parentNode.className;
                const from = this._ilvSeen[key] != null ? this._ilvSeen[key] : 0;
                this._ilvSeen[key] = to;
                if (from === to || to > 100000) return;
                const t0 = performance.now(), dur = 900;
                const step = (t) => { const k = Math.min(1, (t - t0) / dur); b.textContent = fmt(Math.round(from + (to - from) * (1 - Math.pow(1 - k, 3)))); if (k < 1) requestAnimationFrame(step); };
                requestAnimationFrame(step);
            });
            clearInterval(this._ilvT);
            this._ilvT = setInterval(() => {
                const box = document.getElementById('ilvFeed');
                if (!box) { clearInterval(this._ilvT); return; }
                const rows = [...box.children];
                rows.forEach((r) => { const sm = r.querySelector('small'); if (sm) sm.textContent = this._iniAgo(Number(r.dataset.at)); });
                if (rows.length < 2) return;
                const i = rows.findIndex((r) => r.classList.contains('on'));
                rows[i]?.classList.remove('on'); rows[(i + 1) % rows.length].classList.add('on');
            }, 3000);
        },

        // the student's own requests, at the top of the page, with the ways to reach us
        _iniMineBox() {
            const s = this._sh, mine = (s.inits || []).filter((x) => this._iniMine(x.id));
            if (!mine.length) return '';
            return `<section class="ini-mine"><div class="ini-mine-h"><i data-lucide="package-check"></i><b>${mine.length > 1 ? 'طلباتك' : 'طلبك'}</b></div>
                ${mine.map((x) => {
                    const st = this._iniStatus(x.id), r = (s.req || {})[x.id], pic = imgSrc(x.img);
                    return `<button class="ini-mine-row" onclick="app.iniShow(${jsArg(x.id)})">${pic ? `<img src="${esc(pic)}" alt="">` : '<span class="ph"><i data-lucide="gift"></i></span>'}
                        <span class="tx"><b dir="auto">${esc(x.t)}</b>${this._iniPosBox(x.id)}<em class="${st[2]}"><i data-lucide="${st[1]}"></i>${st[0]}</em>${r && r.msg ? `<small class="ini-adm">${esc(r.msg)}</small>` : ''}${r && r.gov ? `<small>${esc(r.gov)} · ${esc(r.dist || '')}</small>` : ''}</span><i data-lucide="chevron-left" class="go"></i></button>`;
                }).join('')}
                <div class="ini-mine-c"><small>عندك استفسار؟</small>${contactBtns(true)}</div></section>`;
        },

        _iniCard(x) {
            const mine = this._iniMine(x.id), over = this._iniOver(x), when = this._iniWhen(x), left = this._iniLeft(x), pic = imgSrc(x.img);
            const st = mine ? this._iniStatus(x.id) : null, out = !mine && left <= 0;
            return `<article class="ini-card${over ? ' over' : ''}" role="button" tabindex="0" onclick="app.iniShow(${jsArg(x.id)})">
                <span class="ini-img${pic ? '' : ' none'}">${pic ? `<img src="${esc(pic)}" alt="" loading="lazy" decoding="async">` : '<i data-lucide="gift"></i>'}
                    <span class="ini-free"><b>مجاني</b><small><i data-lucide="truck"></i>توصيل مجاني</small></span></span>
                <div class="ini-b">
                    <b dir="auto">${esc(x.t)}</b>
                    ${x.d ? `<p dir="auto">${esc(x.d)}</p>` : ''}
                    ${(() => { const k0 = (this._sh.stats || {})[x.id] || {}, e = (this._sh.extra || {})[x.id] || {}, k = { done: (Number(k0.done) || 0) + (Number(e.done) || 0) }, n = Math.max(this._iniCount(x.id), Number(k0.n) || 0) + (Number(e.n) || 0); return n || k.done ? `<div class="ini-proofline"><span><i data-lucide="users"></i>${fmt(n)} طلب</span>${k.done ? `<span class="ok"><i data-lucide="package-check"></i>${fmt(k.done)} وصل</span>` : ''}</div>` : ''; })()}
                    <div class="ini-meta">${this.isLoggedIn && left !== Infinity ? `<span class="${left <= 5 ? 'end' : ''}"><i data-lucide="package"></i>${left ? 'باقي ' + fmt(left) : 'خلصت'}</span>` : ''}${when ? `<span class="${over ? 'end' : ''}"><i data-lucide="clock"></i>${when}</span>` : ''}${x.place ? `<span><i data-lucide="map-pin"></i>${esc(x.place)}</span>` : ''}</div>
                    ${over ? '' : mine ? `<span class="ini-st ${st[2]}"><i data-lucide="${st[1]}"></i>${st[0]}</span>`
                        : `<button class="ini-join" ${out ? 'disabled' : ''} onclick="event.stopPropagation(); app.iniForm(${jsArg(x.id)})"><i data-lucide="${out ? 'package-x' : 'gift'}"></i>${out ? 'خلصت الكمية' : 'اطلبه مجاناً'}</button>`}
                </div>
            </article>`;
        },

        _iniSheet(id, inner) {
            this.shClose();
            const el = document.createElement('div');
            el.id = 'shSheet'; el.className = 'sh-sheet';
            el.innerHTML = `<div class="sh-panel" role="dialog">${inner}</div>`;
            el.addEventListener('click', (e) => { if (e.target === el && !this._iniBusy) this.shClose(); });
            document.body.appendChild(el);
            document.body.classList.add('sh-open');
            this._sh.open = 'ini:' + id;
            lucide.createIcons();
            requestAnimationFrame(() => el.classList.add('in'));
            return el;
        },

        iniShow(id) {
            const x = this._sh.inits.find((y) => y.id === id);
            if (!x) return;
            const pic = imgSrc(x.img), when = this._iniWhen(x);
            this._iniSheet(id, `<button class="sh-x" onclick="app.shClose()" aria-label="سد"><i data-lucide="x"></i></button>
                ${pic ? `<div class="sh-hero"><img src="${esc(pic)}" alt=""></div>` : '<div class="ini-hero-none"><i data-lucide="gift"></i></div>'}
                <div class="sh-d">
                    <div class="ini-tags"><span class="ini-tag g"><i data-lucide="gift"></i>مجاني</span><span class="ini-tag"><i data-lucide="truck"></i>توصيل مجاني</span></div>
                    <h2 dir="auto">${esc(x.t)}</h2>
                    <div class="ini-meta big">${x.place ? `<span><i data-lucide="map-pin"></i>${esc(x.place)}</span>` : ''}${Number(x.end) > 0 ? `<span><i data-lucide="calendar"></i>${new Date(Number(x.end)).toLocaleDateString('ar-IQ')}${when ? ' · ' + when : ''}</span>` : ''}</div>
                    ${x.d ? `<p dir="auto">${esc(x.d)}</p>` : ''}
                    ${(() => { const ph = Object.values(x.proof || {}).map(imgSrc).filter(Boolean).slice(0, 8); return ph.length ? `<div class="ini-proof"><b><i data-lucide="camera"></i>صور من التوصيل</b><div>${ph.map((u) => `<button onclick="app._iniPhoto(this)"><img src="${esc(u)}" alt="" loading="lazy"></button>`).join('')}</div></div>` : ''; })()}
                    <div id="iniFoot"></div>
                </div>`);
            this._iniSheetFoot(id);
        },
        _iniSheetFoot(id) {
            const s = this._sh, x = s.inits.find((y) => y.id === id), box = document.getElementById('iniFoot');
            if (!x || !box) return;
            const mine = this._iniMine(id), over = this._iniOver(x), left = this._iniLeft(x), link = https(x.link), r = (s.req || {})[id];
            const st = mine ? this._iniStatus(id) : null;
            box.innerHTML = (this.isLoggedIn && left !== Infinity && !mine ? `<div class="ini-count"><b>${fmt(left)}</b><span>${left ? 'باقي من أصل ' + fmt(x.goal) : 'خلصت الكمية'}</span></div>
                <span class="ini-bar"><i style="width:${Math.min(100, Math.round(left / Number(x.goal) * 100))}%"></i></span>` : '') +
                (mine ? `<div class="ini-st big ${st[2]}"><i data-lucide="${st[1]}"></i><div><b>${st[0]}</b>${r && r.msg ? `<small class="ini-adm">ملاحظة من الإدارة: ${esc(r.msg)}</small>` : ''}${r ? `<small>${esc(r.gov)} · ${esc(r.dist)} · ${esc(r.near)}</small><small dir="ltr">${esc(this._iniPhoneFmt(r.phone))}</small>` : ''}</div></div>
                    ${this._iniPosBox(id, true)}
                    ${this._iniNoteBox(r)}
                    ${r && r.st === 'new' ? `<button class="sh-buy ghost" onclick="app.iniCancel(${jsArg(id)}, this)"><i data-lucide="undo-2"></i>الغي طلبي</button>` : ''}
                    ${link ? `<a class="sh-buy ghost" href="${esc(link)}" target="_blank" rel="noopener noreferrer"><i data-lucide="message-circle"></i>رابط المبادرة</a>` : ''}
                    <p class="ini-mine-q">إذا عندك استفسار تواصل ويانا:</p>${contactBtns()}`
                : over ? '<p class="ini-note">هذي المبادرة خلصت. شكراً لكل اللي شاركوا.</p>'
                : left <= 0 ? '<p class="ini-note">خلصت الكمية. تابعنا، تنزل مبادرات ثانية قريب.</p>'
                : `<button class="sh-buy ini-go" onclick="app.iniForm(${jsArg(id)})"><i data-lucide="gift"></i>اطلبه مجاناً</button>`);
            lucide.createIcons();
        },

        _iniPhoto(btn) {
            const im = btn.querySelector('img');
            if (!im) return;
            const lb = document.createElement('div');
            lb.className = 'sh-lb';
            lb.innerHTML = `<img src="${esc(im.src)}" alt=""><button aria-label="سد"><i data-lucide="x"></i></button>`;
            lb.addEventListener('click', (e) => { if (e.target.tagName !== 'IMG') lb.remove(); });
            document.body.appendChild(lb);
            lucide.createIcons();
        },

        // ---------- the request form ----------
        _iniDigits(v) { return String(v || '').replace(/[٠-٩]/g, (d) => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/[۰-۹]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d)).replace(/\D/g, ''); },
        _iniPhone(v) { let d = this._iniDigits(v); if (d.startsWith('964')) d = '0' + d.slice(3); if (d.startsWith('7')) d = '0' + d; return d.slice(0, 11); },
        _iniPhoneFmt(v) { const d = this._iniPhone(v); return [d.slice(0, 4), d.slice(4, 7), d.slice(7, 11)].filter(Boolean).join(' '); },
        iniPhoneIn(el) { el.value = this._iniPhoneFmt(el.value); el.closest('.ini-f')?.classList.toggle('ok', /^07\d{9}$/.test(this._iniPhone(el.value))); },

        iniForm(id) {
            const s = this._sh, x = s.inits.find((y) => y.id === id);
            if (!x) return;
            if (!this.isLoggedIn || !this.authUid) { this.shClose(); this.showToast('سجّل دخولك حتى تطلب'); this.goToAuth('login'); return; }
            if (this._iniOver(x)) return this.showToast('هذي المبادرة خلصت');
            if (this._iniMine(id)) return this.iniShow(id);
            if (this._iniLeft(x) <= 0) return this.showToast('خلصت الكمية');
            if (this._iniTgOn() && !(Date.now() - (s.tgOkAt || 0) < 20 * 60000)) {
                // checked before and found in the channel: no check screen, the form opens now and Telegram is asked quietly
                if (!(s.tgMine && s.tgMine.ok === true && Number(s.tgMine.id))) return this._iniGate(id, 'check');
                this._iniTgQuiet(id);
            }
            let d = {};
            try { d = JSON.parse(localStorage.getItem('iniAddr') || '{}') || {}; } catch (e) {}
            const u = this.currentUser || {};
            const gov = d.gov || this._myGov() || '', phone = d.phone || u.phone || '';
            const govs = ['بغداد', 'البصرة', 'نينوى', 'أربيل', 'السليمانية', 'دهوك', 'حلبجة', 'كركوك', 'الأنبار', 'صلاح الدين', 'ديالى', 'بابل', 'كربلاء', 'النجف', 'واسط', 'القادسية', 'ذي قار', 'ميسان', 'المثنى'];
            const pic = imgSrc(x.img);
            this._iniSheet(id, `<div class="sh-ch"><button class="sh-cx" onclick="app.iniShow(${jsArg(id)})" aria-label="رجوع"><i data-lucide="chevron-right"></i></button><b>معلومات التوصيل</b><button class="sh-cx" onclick="app.shClose()" aria-label="سد"><i data-lucide="x"></i></button></div>
                <div class="ini-form" id="iniForm">
                    <div class="ini-what">${pic ? `<img src="${esc(pic)}" alt="">` : '<span><i data-lucide="gift"></i></span>'}<div><b dir="auto">${esc(x.t)}</b><small><i data-lucide="truck"></i>مجاني ويوصلك لباب البيت</small></div></div>
                    <label class="ini-f"><span><i data-lucide="map"></i>المحافظة</span>
                        <select id="inGov"><option value="">اختار محافظتك</option>${govs.map((g) => `<option ${g === gov ? 'selected' : ''}>${esc(g)}</option>`).join('')}</select></label>
                    <label class="ini-f"><span><i data-lucide="building-2"></i>القضاء</span>
                        <input id="inDist" maxlength="60" value="${esc(d.dist || '')}" placeholder="مثلاً: الكرخ، الزبير، المحمودية"></label>
                    <label class="ini-f"><span><i data-lucide="map-pin"></i>أقرب نقطة دالة</span>
                        <input id="inNear" maxlength="150" value="${esc(d.near || '')}" placeholder="مثلاً: قرب جامع الرحمن، مقابل مدرسة النور"></label>
                    <label class="ini-f ${/^07\d{9}$/.test(this._iniPhone(phone)) ? 'ok' : ''}"><span><i data-lucide="phone"></i>رقم الهاتف</span>
                        <div class="ini-ph"><input id="inPhone" type="tel" dir="ltr" inputmode="tel" autocomplete="tel" maxlength="13" value="${esc(this._iniPhoneFmt(phone))}" placeholder="07XX XXX XXXX" oninput="app.iniPhoneIn(this)"><em><i data-lucide="check"></i></em></div></label>
                    <p class="ini-hint"><i data-lucide="shield-check"></i>معلوماتك تشوفها إدارة التطبيق بس، حتى نوصلك الطلب.</p>
                    <button class="sh-buy ini-send" id="inSend" onclick="app.iniSend(${jsArg(id)})"><i data-lucide="send"></i>إرسال</button>
                </div>`);
        },

        async iniSend(id) {
            const s = this._sh, x = s.inits.find((y) => y.id === id), v = (k) => String((document.getElementById(k) || {}).value || '').trim();
            if (!x || this._iniBusy) return;
            const gov = v('inGov'), dist = v('inDist'), near = v('inNear'), phone = this._iniPhone(v('inPhone'));
            const bad = (k, m) => { const f = document.getElementById(k); f?.closest('.ini-f')?.classList.add('err'); f?.focus(); setTimeout(() => f?.closest('.ini-f')?.classList.remove('err'), 700); this.showToast(m); };
            if (!gov) return bad('inGov', 'اختار محافظتك');
            if (dist.length < 2) return bad('inDist', 'اكتب القضاء');
            if (near.length < 3) return bad('inNear', 'اكتب أقرب نقطة دالة');
            if (!/^07\d{9}$/.test(phone)) return bad('inPhone', 'رقم الهاتف لازم يكون 11 رقم ويبدي بـ 07');
            try { localStorage.setItem('iniAddr', JSON.stringify({ gov, dist, near, phone })); } catch (e) {}
            const box = document.getElementById('iniForm'), panel = box && box.closest('.sh-panel');
            if (!panel) return;
            this._iniBusy = true;
            panel.classList.add('ini-busy');
            panel.insertAdjacentHTML('beforeend', `<div class="ini-wait" id="iniWait"><div class="ini-spin"><i></i><i></i><span><i data-lucide="send"></i></span></div><b>جاري إرسال طلبك...</b><small>لحظات بس</small><span class="ini-prog"><i></i></span></div>`);
            lucide.createIcons();
            const { ref, update, serverTimestamp } = window.firebaseDbHelpers, uid = this.authUid;
            if (this._iniTgOn() && !(Date.now() - (s.tgOkAt || 0) < 20 * 60000)) {
                let c = null;
                try { c = await this._iniWorker('tgcheck'); if (c.ok) s.tgOkAt = Date.now(); } catch (e) {}
                // left the channel since: stop here and ask them to join again
                if (c && c.linked && !c.ok) {
                    this._iniBusy = false;
                    this._iniGate(id, 'no', { u: c.u, n: c.n, left: true });
                    return;
                }
            }
            const send = () => update(ref(window.firebaseDb), {
                ['shopInitReq/' + id + '/' + uid]: { at: serverTimestamp(), n: String((this.currentUser && this.currentUser.fullName) || 'طالب').slice(0, 60), phone, gov, dist: dist.slice(0, 60), near: near.slice(0, 150), st: 'new' },
                ['shopInitJoin/' + id + '/' + uid]: { at: serverTimestamp(), g: gov },
            }).then(() => true, (e) => { console.warn('initiative request', e && (e.code || e.message)); return /permission/i.test(String(e && (e.code || e.message))) ? 'denied' : false; });
            // refused by the database: usually the channel check is older than 30 minutes; ask Telegram again and send once more
            const write = send().then(async (r) => {
                if (r !== 'denied') return r;
                if (!this._iniTgOn()) return false;
                let c = null;
                try { c = await this._iniWorker('tgcheck'); } catch (e) { return false; }
                if (!c.ok) return c.linked ? 'left' : false;
                s.tgOkAt = Date.now();
                return (await send()) === true;
            });
            // no answer for a long time (no internet): stop waiting and say so
            const slow = new Promise((r) => setTimeout(() => r(false), 20000));
            const [res] = await Promise.all([Promise.race([write, slow]), new Promise((r) => setTimeout(r, 5000))]);
            this._iniBusy = false;
            if (res === 'left') { s.tgOkAt = 0; return this._iniGate(id, 'no', { left: true }); }
            const ok = res === true;
            const wait = document.getElementById('iniWait');
            if (!ok) {
                if (!wait) return this.showToast('ما وصل الطلب، حاول مرة ثانية');
                wait.className = 'ini-wait fail';
                wait.innerHTML = `<span class="ini-bad"><i data-lucide="x"></i></span><b>ما وصل طلبك</b><small>تأكد من النت وحاول مرة ثانية</small>
                    <button class="sh-buy" onclick="app._iniRetry()"><i data-lucide="rotate-ccw"></i>حاول مرة ثانية</button>`;
                lucide.createIcons();
                return;
            }
            s.joins[id] = Object.assign({}, s.joins[id], { [uid]: { at: Date.now(), g: gov } });
            s.req = s.req || {}; s.req[id] = { st: 'new', gov, dist, near, phone };
            this._iniReqWatch();
            this._iniRender();
            if (!wait) return;
            wait.className = 'ini-wait done';
            wait.innerHTML = `<div class="ini-ok"><div class="ini-burst">${'<i></i>'.repeat(12)}</div><span class="ini-ring"></span><span class="ini-ring r2"></span>
                    <svg viewBox="0 0 120 120" aria-hidden="true"><circle class="c" cx="60" cy="60" r="54"/><path class="k" d="M36 62 L53 78 L86 44"/></svg></div>
                <b>تم إرسال طلبك بنجاح</b><small>راح نتواصل وياك على رقمك ونوصلك الطلب مجاناً</small>
                <p class="ini-wait-note done-note"><i data-lucide="hourglass"></i><span>${esc(this._iniNote())}</span></p>
                <button class="sh-buy ini-done-btn" onclick="app.shClose()">تمام</button>
                <div class="ini-done-c"><p class="ini-mine-q">إذا عندك استفسار تواصل ويانا:</p>${contactBtns()}</div>`;
            try { navigator.vibrate && navigator.vibrate([30, 60, 40]); } catch (e) {}
        },

        _iniRetry() {
            document.getElementById('iniWait')?.remove();
            document.querySelector('.sh-panel.ini-busy')?.classList.remove('ini-busy');
        },

        // ---------- only members of the Telegram channel may ask (when the panel turns it on) ----------
        _iniTgOn() { const g = this._sh.tg || {}; return g.on === true && /^[A-Za-z]\w{3,31}$/.test(String(g.ch || '')) && /^[A-Za-z]\w{3,31}$/.test(String(g.bot || '')); },
        async _iniWorker(mode) {
            const url = this._tutorUrl();
            if (!window.firebaseAuth || !window.firebaseAuth.currentUser) throw new Error('signin');
            const token = await window.firebaseAuth.currentUser.getIdToken();
            const native = !!(window.Capacitor && typeof window.Capacitor.isNativePlatform === 'function' && window.Capacitor.isNativePlatform());
            const via = native ? 'app' : /iPhone|iPad|iPod/.test(navigator.userAgent) ? (navigator.standalone || (window.matchMedia && matchMedia('(display-mode: standalone)').matches) ? 'ipwa' : 'ios') : 'web';
            // a slow network never leaves the screen spinning: 12 s and it counts as "no answer"
            const ac = typeof AbortController === 'function' ? new AbortController() : null, t = ac ? setTimeout(() => ac.abort(), 12000) : 0;
            let r;
            try { r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + token }, body: JSON.stringify({ mode, via }), ...(ac ? { signal: ac.signal } : {}) }); }
            catch (e) { const x = new Error('net'); x.code = 'net'; throw x; }
            finally { if (t) clearTimeout(t); }
            const j = await r.json().catch(() => ({}));
            if (!r.ok) { const e = new Error(j.error || 'http_' + r.status); e.code = j.error || ''; throw e; }
            return j;
        },
        // The check screen. step: 'check' (asking the server), 'join' (no Telegram account linked yet), 'wait' (the bot was
        // opened; waiting for Start), 'no' (the linked account is not in the channel), 'err'.
        // Members who joined the channel long ago are found the same way: Telegram is asked "is this account in the channel now",
        // nobody has to leave and join again.
        _iniGate(id, step, info) {
            const s = this._sh, x = s.inits.find((y) => y.id === id), g = s.tg || {};
            if (!x) return;
            const ch = String(g.ch), linkReady = s.tgCode && Date.now() - s.tgCode.got < 10 * 60000;
            const botHref = linkReady ? 'https://t.me/' + encodeURIComponent(s.tgCode.bot) + '?start=' + encodeURIComponent(s.tgCode.code) : '';
            // straight into the Telegram app (the t.me website is blocked on some networks), see app.tgHref
            // step 2: open the bot (a real link, so no phone blocks it) when no account is linked, else ask Telegram again from here
            const needBot = step === 'join' || step === 'wait' || (step === 'err' && info && info.relink);
            const step2 = needBot
                ? (botHref ? `<a class="tg-step go big" id="tgCheck" ${app.tgAttrs(botHref)} onclick="app._iniTgOpened(${jsArg(id)})"><span><b>${step === 'wait' ? 'افتح البوت مرة ثانية' : 'تحقق من اشتراكي'}</b><small>يفتح بوت القناة، اضغط Start</small></span><i data-lucide="shield-check"></i></a>`
                    : `<button class="tg-step go big busy" id="tgCheck" disabled><span><b>لحظة...</b><small>نجهز رابط البوت</small></span><i data-lucide="loader"></i></button>`)
                : `<button class="tg-step go" id="tgCheck" onclick="app._iniTgCheck(${jsArg(id)})"><em>2</em><span><b>${step === 'no' ? 'اشتركت، تحقق مرة ثانية' : 'تحقق من اشتراكي'}</b><small>عن طريق بوت القناة</small></span><i data-lucide="shield-check"></i></button>`;
            const body = step === 'check'
                ? `<div class="tg-wait"><div class="ini-spin"><i></i><i></i><span><i data-lucide="send"></i></span></div><b>نتأكد من اشتراكك بالقناة...</b></div>`
                : `<div class="tg-gate">
                    <span class="tg-logo"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M21.9 4.6 18.7 19.7c-.2 1.1-.9 1.3-1.8.8l-4.9-3.6-2.4 2.3c-.3.3-.5.5-1 .5l.4-5L18 6.5c.4-.4-.1-.6-.6-.2L6.2 13.4 1.4 11.9c-1-.3-1.1-1 .2-1.5L20.5 3.1c.9-.3 1.6.2 1.4 1.5Z"/></svg></span>
                    <h3>${needBot ? 'ضغطة وحدة وتطلب' : 'لازم تكون مشترك بقناتنا على التلكرام'}</h3>
                    <p>${needBot ? 'الأشياء المجانية لمشتركين قناة <b dir="ltr">@' + esc(ch) + '</b>. اضغط الزر، ينفتح بوت القناة، اضغط <b>Start</b> وارجع. إذا انت مشترك من قبل لا تطلع ولا ترجع.' : 'الأشياء المجانية لمشتركين قناة <b dir="ltr">@' + esc(ch) + '</b>.'}</p>
                    ${step === 'no' && info && info.left ? `<div class="tg-msg no"><i data-lucide="circle-x"></i><span>يبين طلعت من القناة${info.u ? ' (حسابك <b dir="ltr">@' + esc(info.u) + '</b>)' : ''}. حتى تطلب لازم ترجع تشترك، وبعدها اضغط تحقق.</span></div>` : ''}
                    ${step === 'no' && !(info && info.left) ? `<div class="tg-msg no"><i data-lucide="circle-x"></i><span>${info && (info.u || info.n) ? 'حساب التلكرام <b dir="' + (info.u ? 'ltr' : 'auto') + '">' + esc(info.u ? '@' + info.u : info.n) + '</b> مو مشترك بالقناة.' : 'حساب التلكرام اللي ربطته مو مشترك بالقناة.'} اشترك بالقناة بنفس هذا الحساب وارجع اضغط تحقق.<br><small>• إذا طلبت الانضمام وبعده ينتظر موافقة، انتظر لحد ما ينقبل.<br>• إذا مشترك بحساب تلكرام ثاني، اضغط "اربط حساب تلكرام ثاني" تحت.</small></span></div>` : ''}
                    ${step === 'err' ? `<div class="tg-msg no"><i data-lucide="wifi-off"></i><span>${esc((info && info.msg) || 'ما كدرنا نتحقق هسه، حاول مرة ثانية.')}</span></div>` : ''}
                    ${step === 'wait' ? `<div class="tg-msg"><i data-lucide="loader"></i><span>${info && info.long ? 'بعدنا ننتظر جواب البوت. تأكد ضغطت <b>Start</b> بالبوت، أو اضغط الزر مرة ثانية.' : 'انفتح البوت بالتلكرام. اضغط <b>Start</b> (أو <b>بدء</b>) هناك وارجع هنا، التحقق يصير وحده.'}</span></div>` : ''}
                    ${needBot ? `<div class="tg-steps one">${step2}</div><button class="tg-other" onclick="app._iniTgJoin()">مو مشترك بعد؟ اشترك بالقناة</button>`
                        : `<div class="tg-steps">
                        <button class="tg-step" onclick="app._iniTgJoin()"><em>1</em><span><b>اشترك بالقناة</b><small dir="ltr">t.me/${esc(ch)}</small></span><i data-lucide="external-link"></i></button>
                        ${step2}
                    </div>`}
                    ${step === 'no' ? `<button class="tg-step tg-relink" onclick="app._iniTgRelink(${jsArg(id)})"><span><b>اربط حساب تلكرام ثاني</b><small>إذا اشتراكك بحساب غير هذا</small></span><i data-lucide="repeat"></i></button>` : ''}
                    <p class="ini-hint"><i data-lucide="info"></i>هاي بس أول مرة. بعدها التحقق يصير وحده من التطبيق بدون ما تسوي شي.</p>
                </div>`;
            // keep the bot's answer listener across redraws of this screen
            const keepOff = s.tmFor === id ? s.offTm : null;
            if (keepOff) s.offTm = null;
            this._iniSheet(id, `<div class="sh-ch"><button class="sh-cx" onclick="app.iniShow(${jsArg(id)})" aria-label="رجوع"><i data-lucide="chevron-right"></i></button><b>التحقق من الاشتراك</b><button class="sh-cx" onclick="app.shClose()" aria-label="سد"><i data-lucide="x"></i></button></div>${body}`);
            if (keepOff) { s.offTm = keepOff; s.tmFor = id; }
            s.gate = { id, step };
            if (step === 'check') this._iniTgRun(id);
            if (needBot) { this._iniTgListen(id); if (!linkReady) this._iniTgPrep(id); }
            if (step === 'wait') this._iniTgPoll(id); else this._iniTgPollStop();
        },
        _iniTgJoin() { this.openTg('https://t.me/' + encodeURIComponent(String((this._sh.tg || {}).ch))); },
        // ask the server about the linked Telegram account. quiet: called on coming back to the app while waiting for Start
        async _iniTgRun(id, quiet) {
            const s = this._sh;
            let r;
            try { r = await this._iniWorker('tgcheck'); }
            catch (e) {
                if (quiet || !(s.gate && s.gate.id === id)) return;
                this._iniGate(id, 'err', { msg: e.code === 'no_bot' ? 'التحقق مو شغال هسه، حاول بعدين.' : e.code === 'slow_down' ? 'انتظر دقيقة وحاول مرة ثانية.' : e.code === 'telegram' ? 'التلكرام ما رد علينا هسه، حاول بعد دقيقة.' : 'ما كدرنا نتحقق، تأكد من النت وحاول مرة ثانية.', relink: s.gate.step === 'join' || s.gate.step === 'wait' });
                return;
            }
            if (!(s.gate && s.gate.id === id)) return;
            if (r.ok) return this._iniTgPassed(id);
            // quiet (back from Telegram, or the wait screen asking again): only good news changes the screen; a "no" comes from the bot's answer
            if (quiet) return;
            if (r.linked) this._iniGate(id, 'no', { u: r.u, n: r.n });
            else this._iniGate(id, 'join');
        },
        // the quiet check behind an open form: only a student who left the channel sees anything
        async _iniTgQuiet(id) {
            const s = this._sh;
            let r;
            try { r = await this._iniWorker('tgcheck'); } catch (e) { return; }   // no answer: the send checks again
            if (r.ok) { s.tgOkAt = Date.now(); return; }
            if (r.linked && !this._iniBusy && s.open === 'ini:' + id && document.getElementById('iniForm')) this._iniGate(id, 'no', { u: r.u, n: r.n, left: true });
        },
        // while the wait screen is up, ask the server every 8 s (for 3 minutes): the answer arrives even if the phone
        // dropped the live connection while Telegram was open (the server allows 12 asks a minute)
        _iniTgPoll(id) {
            const s = this._sh;
            if (s.tgPoll && s.tgPoll.id === id) return;
            this._iniTgPollStop();
            const started = Date.now();
            s.tgPoll = { id, t: setInterval(() => {
                if (!(s.gate && s.gate.id === id && s.gate.step === 'wait') || s.open !== 'ini:' + id) return this._iniTgPollStop();
                if (Date.now() - started > 180000) { this._iniTgPollStop(); return this._iniGate(id, 'wait', { long: true }); }
                if (document.visibilityState === 'visible') this._iniTgRun(id, true);
            }, 8000) };
        },
        _iniTgPollStop() { const s = this._sh; if (s && s.tgPoll) { clearInterval(s.tgPoll.t); s.tgPoll = null; } },
        _iniTgPassed(id) {
            const s = this._sh;
            this._iniTgPollStop();
            s.tgOkAt = Date.now(); s.gate = null; s.tgCode = null;
            try { localStorage.removeItem('isp_tg_pend'); } catch (e) {}
            this.showToast('تم التحقق، انت مشترك بالقناة');
            this.iniForm(id);
        },
        async _iniTgCheck(id) {
            const b = document.getElementById('tgCheck');
            if (b) { b.disabled = true; b.classList.add('busy'); }
            await this._iniTgRun(id);
            if (b && b.isConnected) { b.disabled = false; b.classList.remove('busy'); }
        },
        // a one-time code made ahead, so the bot opens straight from the tap (a link opened after waiting is blocked on many phones)
        async _iniTgPrep(id) {
            const s = this._sh;
            if (s.tgPrepping) return;
            s.tgPrepping = true;
            try {
                const r = await this._iniWorker('tglink');
                s.tgCode = { code: String(r.code), bot: String(r.bot || (s.tg || {}).bot || ''), got: Date.now() };
            } catch (e) {
                s.tgPrepping = false;
                if (s.gate && s.gate.id === id) this._iniGate(id, 'err', { msg: e.code === 'no_bot' ? 'التحقق مو شغال هسه، حاول بعدين.' : 'ما كدرنا نجهز رابط البوت، تأكد من النت وحاول مرة ثانية.', relink: false });
                return;
            }
            s.tgPrepping = false;
            if (s.gate && s.gate.id === id && (s.gate.step === 'join' || s.gate.step === 'wait' || s.gate.step === 'err')) this._iniGate(id, s.gate.step === 'err' ? 'join' : s.gate.step);
        },
        _iniTgRelink(id) { this._sh.tgCode = null; this._iniGate(id, 'join'); },
        _iniTgOpened(id) {
            const s = this._sh;
            // remembered for when the student comes back (the bot's button may open the app afresh)
            try { localStorage.setItem('isp_tg_pend', JSON.stringify({ id, at: Date.now() })); } catch (e) {}
            // after the link has done its work, show the waiting note (the code stays usable for a second tap)
            setTimeout(() => { if (s.gate && s.gate.id === id && s.gate.step !== 'wait') this._iniGate(id, 'wait'); }, 300);
        },
        // the bot writes tgMember/{uid}; any change after the screen opened is the answer (no clock comparison: a phone's clock may be off)
        _iniTgListen(id) {
            const s = this._sh;
            if (s.offTm && s.tmFor === id) return;
            if (s.offTm) s.offTm();
            const { ref, onValue } = window.firebaseDbHelpers;
            let first = true, prev = null;
            s.tmFor = id;
            s.offTm = onValue(ref(window.firebaseDb, 'tgMember/' + this.authUid), (snap) => {
                const v = snap.val(), stamp = v ? String(v.at) + ':' + String(v.id) + ':' + String(v.ok) : '';
                if (first) { first = false; prev = stamp; return; }
                if (stamp === prev || !v || !(s.gate && s.gate.id === id)) return;
                prev = stamp;
                if (v.ok) this._iniTgPassed(id);
                else this._iniGate(id, 'no', { u: v.u, n: v.n });
            }, () => {});
        },

        async iniCancel(id, btn) {
            const s = this._sh, x = s.inits.find((y) => y.id === id);
            if (!x || !(await this.ask({ icon: 'undo-2', title: 'تلغي طلبك؟', text: x.t, ok: 'الغيه', cancel: 'خليه' }))) return;
            if (btn) btn.disabled = true;
            const { ref, update } = window.firebaseDbHelpers, uid = this.authUid;
            try {
                await update(ref(window.firebaseDb), { ['shopInitReq/' + id + '/' + uid]: null, ['shopInitJoin/' + id + '/' + uid]: null });
                if (s.joins[id]) { s.joins[id] = Object.assign({}, s.joins[id]); delete s.joins[id][uid]; }
                if (s.req) delete s.req[id];
                if (s.reqOff && s.reqOff[id]) { s.reqOff[id](); delete s.reqOff[id]; }
                this.showToast('انلغى طلبك');
                this._iniRender();
                this._iniSheetFoot(id);
            } catch (e) {
                this.showToast('ما انلغى، يمكن الطلب صار بالطريق');
                if (btn && btn.isConnected) btn.disabled = false;
            }
        },

        shClose(force) {
            if (this._iniBusy && !force) return;
            if (force) this._iniBusy = false;
            document.querySelectorAll('#shSheet, .sh-lb').forEach((n) => n.remove());
            document.body.classList.remove('sh-open');
            if (this._sh) { this._sh.open = ''; this._sh.gate = null; if (this._sh.offTm) { this._sh.offTm(); this._sh.offTm = null; this._sh.tmFor = null; } }
        },
    });
})();
