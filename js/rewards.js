// متجر الجوائز: prizes bought with the student's points (the third tab of the store page, js/shop.js).
// An order takes its price from users/{uid}/points in the same write (app.addPointsAtomic with spend 'w:<order>'), and the
// database rules accept the order only when exactly that was paid (tools/rules.py, "متجر الجوائز"). rwItems/{id} are the
// admin's prizes, rwOrders/{uid}/{id} the student's requests, rwMine/{uid}/{it} when they last took each prize.
// Loaded on demand by app._need('rewards').
(function () {
    const esc = (s) => escapeHtml(String(s == null ? '' : s));
    const https = (u) => (/^https:\/\/[^\s"'<>]+$/.test(String(u || '')) ? String(u) : '');
    const imgSrc = (u) => (/^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/.test(String(u || '')) ? u : https(u));
    const fmt = (n) => Math.max(0, Math.round(Number(n) || 0)).toLocaleString('en-US');
    const GOVS = ['بغداد', 'البصرة', 'نينوى', 'أربيل', 'السليمانية', 'دهوك', 'حلبجة', 'كركوك', 'الأنبار', 'صلاح الدين', 'ديالى', 'بابل', 'كربلاء', 'النجف', 'واسط', 'القادسية', 'ذي قار', 'ميسان', 'المثنى'];
    const ST = { new: ['وصلنا طلبك', 'clock', 'w'], prep: ['يتجهز', 'package', 'w'], sent: ['بالطريق إلك', 'truck', 'b'], done: ['وصلتك', 'circle-check', 'g'], rejected: ['انرفض ورجعتلك النقاط', 'circle-x', 'r'] };

    Object.assign(app, {
        _rwState() {
            if (!this._rw) this._rw = { items: [], il: false, bal: null, orders: [], mine: {}, uid: '' };
            const r = this._rw;
            if (!window.firebaseDb) return r;
            const { ref, onValue } = window.firebaseDbHelpers;
            if (!r.offI) r.offI = onValue(ref(window.firebaseDb, 'rwItems'), (snap) => {
                const v = snap.val() || {};
                r.items = Object.keys(v).map((id) => Object.assign({ id }, v[id])).filter((x) => x && x.n && !x.h)
                    .sort((a, b) => (Number(a.o) || 0) - (Number(b.o) || 0) || (Number(a.c) || 0) - (Number(b.c) || 0));
                r.il = true; this._rwRefresh();
            }, () => { r.il = true; this._rwRefresh(); });
            // the student's own nodes, again after another account signs in
            const uid = this.isLoggedIn ? this.authUid : '';
            if (r.uid !== uid) {
                (r.offU || []).forEach((f) => f()); r.offU = []; r.uid = uid; r.bal = null; r.orders = []; r.mine = {};
                if (uid) r.offU = [
                    onValue(ref(window.firebaseDb, 'rwOrders/' + uid), (snap) => { const v = snap.val() || {}; r.orders = Object.keys(v).map((id) => Object.assign({ id }, v[id])).sort((a, b) => (Number(b.at) || 0) - (Number(a.at) || 0)); this._rwRefresh(); }, () => {}),
                    onValue(ref(window.firebaseDb, 'rwMine/' + uid), (snap) => { r.mine = snap.val() || {}; this._rwRefresh(); }, () => {}),
                ];
            }
            if (!r.tick) r.tick = setInterval(() => { if (this.currentView === 'storeView' && this._sh && this._sh.tab === 'rw' && !this._sh.open) this._rwRender(); }, 20000);
            return r;
        },
        _rwRefresh() { if (this.currentView === 'storeView' && this._sh && this._sh.tab === 'rw') { if (this._sh.open && /^ini:rw/.test(this._sh.open)) return; this._rwRender(); } },
        _rwLeft() { return Math.max(0, Math.round(Number((this.currentUser || {}).points) || 0)); },
        // days until the same prize can be taken again (0 = now)
        _rwWait(x) { const at = Number(((this._rw && this._rw.mine) || {})[x.id]) || 0, gap = Number(x.gap) || 0; if (!at || !gap) return 0; return Math.max(0, Math.ceil((at + gap * 86400000 - Date.now()) / 86400000)); },

        _rwRender() {
            const body = document.getElementById('shBody');
            if (!body) return;
            const r = this._rwState();
            if (!this.isLoggedIn) {
                body.innerHTML = `<div class="rw"><div class="rw-top"><div class="rw-bal"><small>متجر الجوائز</small><b>بدّل نقاطك بجوائز حقيقية</b></div><p>اجمع نقاط من الدراسة والتحديات وعجلة الحظ، وبدّلها بجوائز توصلك لبيتك.</p>
                    <button class="sh-buy" onclick="app.goToAuth('login')"><i data-lucide="log-in"></i>سجل دخول وابدي تجمع</button></div>${this._rwItemsHtml(true)}</div>`;
                lucide.createIcons();
                return;
            }
            if (!r.il) { body.innerHTML = '<div class="sh-load">' + '<i></i>'.repeat(4) + '</div>'; return; }
            const left = this._rwLeft();
            const orders = r.orders.slice(0, 20), items = r.items;
            body.innerHTML = `<div class="rw">
                <div class="rw-top">
                    <div class="rw-row"><div class="rw-bal"><small>نقاطك</small><b>${fmt(left)}<span>نقطة</span></b></div></div>
                    <p>بدّل نقاطك بجوائز حقيقية توصلك لبيتك</p>
                </div>
                ${this._rwItemsHtml(false)}
                ${orders.length ? `<div class="rw-h"><b>طلباتي</b></div><div class="rw-orders">${orders.map((o) => {
                    const st = ST[o.st] || ST.new, it = items.find((x) => x.id === o.it);
                    return `<div class="rw-o"><span class="rw-oi ${st[2]}"><i data-lucide="${st[1]}"></i></span><div><b>${esc(it ? it.n : 'جائزة')}</b><small>${st[0]} · ${fmt(o.c)} نقطة</small>${o.msg ? `<small class="ini-adm">ملاحظة من الإدارة: ${esc(o.msg)}</small>` : ''}</div></div>`;
                }).join('')}</div>` : ''}
            </div>`;
            lucide.createIcons();
        },
        _rwItemsHtml(guest) {
            const r = this._rw || { items: [] }, left = guest ? 0 : this._rwLeft();
            if (!r.il) return '<div class="sh-load">' + '<i></i>'.repeat(2) + '</div>';
            if (!r.items.length) return '<div class="sh-empty"><b>الجوائز تنزل قريباً</b><small>اجمع نقاطك من هسه، وأول ما تنزل تكدر تطلب</small></div>';
            return `<div class="rw-h"><b>الجوائز</b></div><div class="rw-grid">${r.items.map((x) => {
                const pic = imgSrc(x.img), c = Number(x.c) || 0, pct = Math.min(100, c ? left / c * 100 : 0), wait = guest ? 0 : this._rwWait(x), out = x.left != null && Number(x.left) <= 0;
                let foot;
                if (guest) foot = '<span class="rw-need">سجل دخول حتى تطلب</span>';
                else if (out) foot = '<span class="rw-need">خلصت الكمية</span>';
                else if (wait) foot = `<span class="rw-need">تكدر تطلبها بعد ${wait} يوم</span>`;
                else if (left >= c) foot = `<button class="rw-go" onclick="app.rwOrder('${esc(x.id)}')"><i data-lucide="gift"></i>اطلبها</button>`;
                else foot = `<span class="rw-need">باقيلك ${fmt(c - left)} نقطة</span>`;
                return `<div class="rw-it ${!guest && left >= c && !wait && !out ? 'ready' : ''}">
                    <div class="rw-pic ${pic ? 'has' : ''}" ${pic ? `onclick="app.rwPic('${esc(x.id)}')" role="button" aria-label="شوف الصورة كاملة"` : ''}>${pic ? `<img src="${esc(pic)}" alt="" loading="lazy"><span class="rw-zoom"><i data-lucide="maximize-2"></i></span>` : '<i data-lucide="gift"></i>'}<span class="rw-price">${fmt(c)} نقطة</span></div>
                    <div class="rw-in"><b>${esc(x.n)}</b>${x.d ? `<small>${esc(x.d)}</small>` : ''}
                        ${guest ? '' : `<div class="rw-bar sm"><i style="width:${pct}%"></i></div>`}${foot}</div></div>`;
            }).join('')}</div>`;
        },

        // the prize's picture full screen (pinch or double-tap to zoom), with the news photo viewer
        rwPic(id) {
            const x = this._rw && this._rw.items.find((y) => y.id === id), src = x && imgSrc(x.img);
            if (src && this.openImageViewer) this.openImageViewer({ src });
        },
        rwOrder(id) {
            const r = this._rw, x = r && r.items.find((y) => y.id === id);
            if (!x || !this.isLoggedIn) return;
            if (this._rwLeft() < Number(x.c)) return this.showToast('نقاطك ما تكفي بعد');
            let d = {};
            try { d = JSON.parse(localStorage.getItem('iniAddr') || '{}') || {}; } catch (e) {}
            const u = this.currentUser || {}, gov = d.gov || u.governorate || '', phone = d.phone || u.phone || '', pic = imgSrc(x.img);
            this._iniSheet('rw', `<div class="sh-ch"><span></span><b>طلب الجائزة</b><button class="sh-cx" onclick="app.shClose()" aria-label="سد"><i data-lucide="x"></i></button></div>
                <div class="ini-form" id="rwForm">
                    <div class="ini-what">${pic ? `<img src="${esc(pic)}" alt="" onclick="app.rwPic('${esc(x.id)}')">` : '<span><i data-lucide="gift"></i></span>'}<div><b>${esc(x.n)}</b><small><i data-lucide="award"></i>${fmt(x.c)} نقطة · يبقى عندك ${fmt(this._rwLeft() - x.c)}</small></div></div>
                    <label class="ini-f"><span><i data-lucide="map"></i>المحافظة</span>
                        <select id="rwGov"><option value="">اختار محافظتك</option>${GOVS.map((g) => `<option ${g === gov ? 'selected' : ''}>${esc(g)}</option>`).join('')}</select></label>
                    <label class="ini-f"><span><i data-lucide="building-2"></i>القضاء أو المنطقة</span><input id="rwDist" maxlength="60" value="${esc(d.dist || '')}" placeholder="مثلاً: الكرخ، الزبير"></label>
                    <label class="ini-f"><span><i data-lucide="map-pin"></i>أقرب نقطة دالة</span><input id="rwNear" maxlength="150" value="${esc(d.near || '')}" placeholder="مثلاً: قرب جامع الرحمن"></label>
                    <label class="ini-f"><span><i data-lucide="phone"></i>رقم الهاتف</span><input id="rwPhone" type="tel" dir="ltr" inputmode="tel" maxlength="13" value="${esc(this._iniPhoneFmt ? this._iniPhoneFmt(phone) : phone)}" placeholder="07XX XXX XXXX"></label>
                    <p class="ini-hint"><i data-lucide="truck"></i>راح نتواصل وياك على رقمك حتى نوصلك الجائزة.</p>
                    <button class="sh-buy" id="rwSend" onclick="app.rwSend('${esc(x.id)}')"><i data-lucide="send"></i>أكد الطلب</button>
                </div>`);
        },
        async rwSend(id) {
            const r = this._rw, x = r && r.items.find((y) => y.id === id), v = (k) => String((document.getElementById(k) || {}).value || '').trim();
            if (!x || this._rwBusy2 || !window.firebaseDb) return;
            const gov = v('rwGov'), dist = v('rwDist'), near = v('rwNear'), phone = this._iniPhone ? this._iniPhone(v('rwPhone')) : v('rwPhone').replace(/\D/g, '');
            const bad = (k, m) => { const f = document.getElementById(k); f?.closest('.ini-f')?.classList.add('err'); f?.focus(); setTimeout(() => f?.closest('.ini-f')?.classList.remove('err'), 700); this.showToast(m); };
            if (!gov) return bad('rwGov', 'اختار محافظتك');
            if (dist.length < 2) return bad('rwDist', 'اكتب القضاء أو المنطقة');
            if (near.length < 3) return bad('rwNear', 'اكتب أقرب نقطة دالة');
            if (!/^07\d{9}$/.test(phone)) return bad('rwPhone', 'رقم الهاتف لازم يكون 11 رقم ويبدي بـ 07');
            try { const o = JSON.parse(localStorage.getItem('iniAddr') || '{}') || {}; localStorage.setItem('iniAddr', JSON.stringify(Object.assign(o, { gov, dist, near, phone }))); } catch (e) {}
            const c = Number(x.c) || 0;
            if (this._rwLeft() < c) return this.showToast('نقاطك ما تكفي بعد');
            const uid = this.authUid, oid = 'o' + Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
            const { serverTimestamp } = window.firebaseDbHelpers;
            const upd = {
                ['rwOrders/' + uid + '/' + oid]: { it: x.id, c, n: String((this.currentUser && this.currentUser.fullName) || 'طالب').slice(0, 60), phone, gov, dist: dist.slice(0, 60), near: near.slice(0, 150), st: 'new', at: serverTimestamp() },
                ['rwMine/' + uid + '/' + x.id]: serverTimestamp(),
            };
            if (x.left != null) upd['rwItems/' + x.id + '/left'] = Number(x.left) - 1;
            const btn = document.getElementById('rwSend');
            if (btn) { btn.disabled = true; btn.innerHTML = '<i data-lucide="loader"></i>جاي يرسل...'; lucide.createIcons(); }
            this._rwBusy2 = true;
            try {
                // the price leaves the student's points in the same write as the order (the rules check both together)
                const after = await this.addPointsAtomic(-c, { reject: true, spend: 'w:' + oid, extra: upd });
                if (after == null) throw new Error('not paid');
                this.shClose();
                this.showToast('وصلنا طلبك 🎁 راح نتواصل وياك');
                this._rwRender();
            } catch (e) {
                this.showToast('ما انرسل. يمكن الكمية خلصت أو نقاطك تغيرت، ارجع جرب');
                if (btn) { btn.disabled = false; btn.innerHTML = '<i data-lucide="send"></i>أكد الطلب'; lucide.createIcons(); }
            } finally { this._rwBusy2 = false; }
        },
    });
})();
