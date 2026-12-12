// تجمع دراسي: a student makes a study gathering and gets a 6-digit number and a 6-digit secret code to give friends;
// a friend types both and walks into the same 3D room (js/gather3d.js), sitting as the 3D anime character they chose.
// Inside: names over heads, a shared timer on the wall, a chat whose messages pop over the writer's head, reactions.
// Loaded on demand by app._need('gather').
//
// gather/{id}/meta {n, o, at}            the room (its owner may rename or delete it)
//            /m/{uid} {n, c, s, at, k, st, mins}   a member: name, character, seat, heartbeat (0 when gone), the code
//            /ch/{key} {u, n, t, at}      chat         /rx/{key} {u, e, at} reactions (short-lived)
//            /tm {end, dur, by, run}      the shared timer
// gatherKey/{id}  the secret code (only the owner reads it; the rules check a joiner's k against it)
// gatherMine/{uid}/{id} {n, at}           my gatherings, to go back with one tap
(function () {
    const esc = (s) => escapeHtml(String(s == null ? '' : s));
    const H = () => window.firebaseDbHelpers;
    const R = (p) => H().ref(window.firebaseDb, p);
    const SEATS = 6, HEART = 25000, GONE = 70000, CHAR_KEY = 'isp:gt:char';
    const RX = { heart: '❤️', fire: '🔥', clap: '👏', book: '📚', tea: '☕', star: '⭐' };
    const digits = (n) => { let s = ''; for (let i = 0; i < n; i++) s += Math.floor(Math.random() * 10); return s; };
    const clock = (ms) => { const s = Math.max(0, Math.round(ms / 1000)), m = Math.floor(s / 60); return String(m).padStart(2, '0') + ':' + String(s % 60).padStart(2, '0'); };
    const newKey = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
    const spaced = (s) => String(s).replace(/^(\d{3})(\d{3})$/, '$1 $2');
    let MOD = null, ST = null;
    const loadMod = () => MOD ? Promise.resolve(MOD) : import(new URL('js/gather3d.js?v=' + (window.APP_VER || '1'), document.baseURI).href).then((m) => (MOD = m));
    const webgl = () => { try { const c = document.createElement('canvas'); return !!(c.getContext('webgl2') || c.getContext('webgl')); } catch (e) { return false; } };
    // the characters (same list as js/gather3d.js, kept here so the lobby opens without the 3D code)
    const CH = [['Sendagaya_Shino', 'شينو'], ['Vivi', 'فيفي'], ['HairSample_Female', 'ميكا'], ['Sendagaya_Shibu', 'شيبو'], ['Victoria_Rubin', 'روبين'], ['Vita', 'فيتا'], ['HairSample_Male', 'ريو'], ['Sakurada_Fumiriya', 'فومي']];

    Object.assign(app, {
        _gtBase() { return this._isNative() ? 'https://efcegxsax-glitch.github.io/Shop-Iraq-/' : ''; },
        _gtChar() { try { const c = localStorage.getItem(CHAR_KEY); if (CH.some((x) => x[0] === c)) return c; } catch (e) {} return CH[0][0]; },
        _gtName() { return String((this.currentUser && this.currentUser.fullName) || 'طالب').slice(0, 60); },
        _gtPics(sel) {
            return `<div class="gt-chars">${CH.map(([id, n]) => `<button type="button" class="gt-ch${id === sel ? ' on' : ''}" data-c="${id}" onclick="app.gtPick(this.dataset.c)"><img src="${this._gtBase()}g3d/p/${id}.jpg" alt="" loading="lazy"><span>${n}</span></button>`).join('')}</div>`;
        },
        gtPick(id) { try { localStorage.setItem(CHAR_KEY, id); } catch (e) {} document.querySelectorAll('.gt-ch').forEach((b) => b.classList.toggle('on', b.dataset.c === id)); },

        // ---------- the lobby ----------
        async gtOpen() {
            const box = document.getElementById('gtContent'); if (!box) return;
            if (!this.isLoggedIn || !this.authUid) { box.innerHTML = '<div class="gt-wrap"><div class="gt-empty">سجّل دخولك حتى تسوي تجمع أو تدخل تجمع أصدقائك</div></div>'; return; }
            box.innerHTML = `<div class="gt-wrap">
                <div class="gt-hero"><div class="gt-hero-t"><b>ادرس ويّا أصدقائك</b><span>بغرفة ثلاثية الأبعاد، كل واحد بشخصيته</span></div>
                    <p>سوّي تجمع وانطي أصدقائك الرقم والرمز، أو ادخل تجمع صديقك. تشوفون بعض، وتشتغلون على مؤقت واحد، وتحجون بالدردشة.</p></div>
                <div class="gt-two">
                    <button class="gt-act" onclick="app.gtNewSheet()"><span class="gt-ic a"><i data-lucide="plus"></i></span><b>سوّي تجمع</b><small>تاخذ رقم ورمز سري</small></button>
                    <button class="gt-act" onclick="app.gtJoinSheet()"><span class="gt-ic b"><i data-lucide="key-round"></i></span><b>ادخل برمز</b><small>صديقك انطاك رقم ورمز؟</small></button>
                </div>
                <div class="gt-sec">تجمعاتي</div><div id="gtMine"><div class="gt-empty">جاي يحمّل...</div></div></div>`;
            lucide.createIcons();
            try {
                const v = (await H().get(R('gatherMine/' + this.authUid))).val() || {};
                const ids = Object.keys(v).sort((a, b) => (v[b].at || 0) - (v[a].at || 0)).slice(0, 12);
                const el = document.getElementById('gtMine'); if (!el) return;
                el.innerHTML = ids.length ? ids.map((id) => `<button class="gt-row" onclick="app.gtEnter('${id}')"><span class="gt-row-ic"><i data-lucide="users"></i></span><span class="gt-row-t"><b>${esc(v[id].n)}</b><small># ${spaced(id)}</small></span><span class="gt-go">ادخل</span></button>`).join('')
                    : '<div class="gt-empty">ما دخلت أي تجمع بعد. سوّي واحد أو ادخل تجمع صديقك.</div>';
                lucide.createIcons();
            } catch (e) { const el = document.getElementById('gtMine'); if (el) el.innerHTML = '<div class="gt-empty">ما انحملت القائمة، تأكد من النت</div>'; }
        },
        _gtSheet(html) {
            this._gtCloseSheet();
            const el = document.createElement('div'); el.className = 'gt-sheet-bg'; el.id = 'gtSheet';
            el.innerHTML = `<div class="gt-sheet" role="dialog"><span class="gt-grip"></span>${html}</div>`;
            el.addEventListener('click', (e) => { if (e.target === el) this._gtCloseSheet(); });
            document.body.appendChild(el); requestAnimationFrame(() => el.classList.add('on')); lucide.createIcons();
        },
        _gtCloseSheet() { const el = document.getElementById('gtSheet'); if (el) el.remove(); },
        gtNewSheet() {
            this._gtSheet(`<h3>تجمع جديد</h3><p class="gt-s">اختار اسم وشخصيتك، وتاخذ رقم ورمز تشاركهم</p>
                <label class="gt-l">اسم التجمع</label><input id="gtNm" class="gt-in" maxlength="40" placeholder="مثلاً: شلة الفيزياء" value="">
                <label class="gt-l">شخصيتك</label>${this._gtPics(this._gtChar())}
                <button class="gt-btn" id="gtGo" onclick="app.gtCreate()"><i data-lucide="sparkles"></i>سوّي التجمع</button>`);
        },
        async gtCreate() {
            const n = String((document.getElementById('gtNm') || {}).value || '').trim().slice(0, 40) || 'تجمع ' + this._gtName().split(' ')[0];
            const b = document.getElementById('gtGo'); if (b) { b.disabled = true; b.textContent = 'جاي يسوي...'; }
            const uid = this.authUid, k = digits(6), now = Date.now();
            for (let tries = 0; tries < 5; tries++) {
                const id = String(100000 + Math.floor(Math.random() * 900000));
                try {
                    await H().update(H().ref(window.firebaseDb), {
                        ['gatherKey/' + id]: k,
                        ['gather/' + id + '/meta']: { n, o: uid, at: now },
                        ['gather/' + id + '/m/' + uid]: { n: this._gtName(), c: this._gtChar(), s: 0, at: 0, k },
                        ['gatherMine/' + uid + '/' + id]: { n, at: now },
                    });
                    this._gtShowCode(id, k, n); return;
                } catch (e) { /* that number is taken: try another */ }
            }
            if (b) { b.disabled = false; b.textContent = 'سوّي التجمع'; }
            this.showToast('ما صار، تأكد من النت وحاول مرة ثانية');
        },
        _gtShareText(id, k, n) { return `تعال ادرس ويّاي بتجمع «${n}» بتطبيق أكادمي السادس 📚\nرقم التجمع: ${id}\nالرمز السري: ${k}\nافتح التطبيق ← المزيد ← تجمع دراسي ← ادخل برمز\nhttps://efcegxsax-glitch.github.io/Shop-Iraq-/`; },
        _gtShowCode(id, k, n) {
            this._gtShare = { id, k, n };
            this._gtSheet(`<h3>${esc(n)}</h3><p class="gt-s">انطي أصدقائك هذا الرقم والرمز حتى يدخلون</p>
                <div class="gt-code"><small>رقم التجمع</small><b dir="ltr">${spaced(id)}</b><small>الرمز السري</small><div class="gt-dig" dir="ltr">${k.split('').map((d) => `<span>${d}</span>`).join('')}</div></div>
                <div class="gt-row2"><button class="gt-btn sec" onclick="app.gtCopy()"><i data-lucide="copy"></i>نسخ</button><button class="gt-btn wa" onclick="app.gtWa()"><i data-lucide="message-circle"></i>واتساب</button></div>
                <button class="gt-btn" onclick="app.gtEnter('${id}')"><i data-lucide="log-in"></i>ادخل التجمع</button>`);
        },
        gtCopy() { const s = this._gtShare; if (!s) return; const t = this._gtShareText(s.id, s.k, s.n); (navigator.clipboard ? navigator.clipboard.writeText(t) : Promise.reject()).then(() => this.showToast('انتسخ، الصقه لأصدقائك'), () => this.showToast('الرقم ' + s.id + ' والرمز ' + s.k)); },
        gtWa() { const s = this._gtShare; if (!s) return; window.open('https://wa.me/?text=' + encodeURIComponent(this._gtShareText(s.id, s.k, s.n)), '_blank'); },
        gtJoinSheet() {
            this._gtSheet(`<h3>ادخل تجمع</h3><p class="gt-s">اكتب الرقم والرمز اللي انطاك ياهم صديقك</p>
                <label class="gt-l">رقم التجمع</label><input id="gtId" class="gt-in gt-num" inputmode="numeric" maxlength="7" dir="ltr" placeholder="000 000" oninput="this.value=this.value.replace(/[^0-9٠-٩]/g,'')">
                <label class="gt-l">الرمز السري</label><input id="gtK" class="gt-in gt-num code" inputmode="numeric" maxlength="6" dir="ltr" placeholder="••••••" oninput="this.value=this.value.replace(/[^0-9٠-٩]/g,'')">
                <label class="gt-l">شخصيتك</label>${this._gtPics(this._gtChar())}
                <button class="gt-btn" id="gtGo" onclick="app.gtJoin()"><i data-lucide="sparkles"></i>ادخل</button>`);
        },
        async gtJoin() {
            const num = (v) => String(v || '').replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x660)).replace(/[^0-9]/g, '');
            const id = num((document.getElementById('gtId') || {}).value), k = num((document.getElementById('gtK') || {}).value);
            if (id.length !== 6) return this.showToast('رقم التجمع 6 أرقام');
            if (k.length !== 6) return this.showToast('الرمز السري 6 أرقام');
            const b = document.getElementById('gtGo'); if (b) { b.disabled = true; b.textContent = 'جاي يدخل...'; }
            const uid = this.authUid;
            try {
                await H().set(R('gather/' + id + '/m/' + uid), { n: this._gtName(), c: this._gtChar(), s: 0, at: 0, k });
                const meta = (await H().get(R('gather/' + id + '/meta'))).val() || {};
                await H().set(R('gatherMine/' + uid + '/' + id), { n: String(meta.n || 'تجمع').slice(0, 40), at: Date.now() }).catch(() => {});
                this.gtEnter(id);
            } catch (e) {
                if (b) { b.disabled = false; b.innerHTML = '<i data-lucide="sparkles"></i>ادخل'; lucide.createIcons(); }
                this.showToast('الرقم أو الرمز غلط، تأكد منهم ويّا صديقك');
            }
        },

        // ---------- inside the room ----------
        async gtEnter(id) {
            this._gtCloseSheet();
            if (!webgl()) { this.showToast('جهازك ما يدعم العرض ثلاثي الأبعاد'); return; }
            if (ST) this._gtLeave(true);
            const uid = this.authUid;
            let meta, mine;
            try { [meta, mine] = await Promise.all([H().get(R('gather/' + id + '/meta')), H().get(R('gather/' + id + '/m/' + uid))]); }
            catch (e) { this.showToast('ما عندك دخول لهذا التجمع. اطلب الرقم والرمز من صاحبه'); H().set(R('gatherMine/' + uid + '/' + id), null).catch(() => {}); this.gtOpen(); return; }
            if (!meta.exists() || !mine.exists()) { this.showToast('التجمع انمسح أو انشالت عضويتك'); H().set(R('gatherMine/' + uid + '/' + id), null).catch(() => {}); this.gtOpen(); return; }
            const el = document.createElement('div'); el.className = 'gt-scene'; el.id = 'gtScene';
            el.innerHTML = `<div class="gt-3d" id="gt3d"></div><div class="gt-tags" id="gtTags"></div>
                <div class="gt-hud">
                    <div class="gt-top"><button class="gt-ib" onclick="app.gtExit()" aria-label="اطلع"><i data-lucide="log-out"></i></button><div class="gt-tt"><b id="gtTitle">${esc(meta.val().n)}</b><small id="gtSub"># ${spaced(id)}</small></div><button class="gt-share" onclick="app.gtShareIn()"><i data-lucide="share-2"></i>شارك</button></div>
                    <div class="gt-load" id="gtLoad"><span></span><b>جاي يجهز الغرفة...</b></div>
                    <div class="gt-bot">
                        <div class="gt-rx">${Object.keys(RX).map((k) => `<button onclick="app.gtReact('${k}')" aria-label="${k}">${RX[k]}</button>`).join('')}</div>
                        <div class="gt-bar"><button class="gt-ib" onclick="app.gtTimerSheet()" aria-label="المؤقت"><i data-lucide="timer"></i></button>
                            <input id="gtMsg" class="gt-msg" maxlength="300" placeholder="اكتب لأصدقائك..." onkeydown="if(event.key==='Enter')app.gtSend()">
                            <button class="gt-ib send" onclick="app.gtSend()" aria-label="إرسال"><i data-lucide="send"></i></button></div>
                    </div>
                </div>`;
            document.body.appendChild(el); document.body.classList.add('gt-on'); lucide.createIcons();
            ST = { id, el, members: {}, un: [], meta: meta.val(), k: mine.val().k || '', tm: null, bubbles: {}, rx: [], seen: {}, study: 0 };
            let mod; try { mod = await loadMod(); } catch (e) { this.showToast('ما انحمل التجمع، تأكد من النت'); this._gtLeave(true); return; }
            if (!ST || ST.id !== id) return;
            let room; try { room = new mod.Gather3D(document.getElementById('gt3d'), { base: this._gtBase() }); } catch (e) { console.warn(e); this.showToast('ما كدرت أشغل العرض ثلاثي الأبعاد'); this._gtLeave(true); return; }
            ST.room = room; room.onFrame = () => this._gtTags();
            room.start(() => !!ST && this.currentView === 'gatherView');
            room.ready.then(() => { const l = document.getElementById('gtLoad'); if (l) l.classList.add('off'); });
            const { onValue, onChildAdded, query, limitToLast, onDisconnect, update, serverTimestamp } = H();
            // members: who is here, where they sit
            ST.un.push(onValue(R('gather/' + id + '/m'), (s) => {
                if (!ST) return; ST.members = s.val() || {};
                if (!ST.members[uid]) { this.showToast('انشالت عضويتك من التجمع'); this._gtLeave(true); this.gtOpen(); return; }
                this._gtSeats();
            }, () => { if (ST) { this.showToast('انقطع التجمع'); this._gtLeave(true); this.gtOpen(); } }));
            ST.un.push(onValue(R('gather/' + id + '/meta'), (s) => { if (!ST) return; if (!s.exists()) { this.showToast('صاحب التجمع مسحه'); this._gtLeave(true); this.gtOpen(); return; } ST.meta = s.val(); const t = document.getElementById('gtTitle'); if (t) t.textContent = ST.meta.n; }));
            ST.un.push(onValue(R('gather/' + id + '/tm'), (s) => { if (ST) { ST.tm = s.val(); this._gtClock(); } }));
            ST.un.push(onChildAdded(query(R('gather/' + id + '/ch'), limitToLast(1)), (s) => { const v = s.val(); if (!ST || !v || ST.seen[s.key]) return; ST.seen[s.key] = 1; if (Date.now() - (v.at || 0) < 60000) this._gtBubble(v.u, v.t); }));
            ST.un.push(onChildAdded(query(R('gather/' + id + '/rx'), limitToLast(6)), (s) => { const v = s.val(); if (!ST || !v || Date.now() - (v.at || 0) > 15000) return; this._gtFloat(v.u, v.e); if (ST.room) ST.room.glance(v.u); }));
            // I am here: my seat and a heartbeat; gone (at = 0) when the connection drops
            const mref = R('gather/' + id + '/m/' + uid); ST.mref = mref;
            const beat = () => { if (!ST) return; update(mref, { at: serverTimestamp(), n: this._gtName(), c: this._gtChar(), s: this._gtMySeat(), st: 's' }).catch(() => {}); };
            try { onDisconnect(mref).update({ at: 0 }); } catch (e) {}
            beat(); ST.hb = setInterval(beat, HEART);
            ST.tick = setInterval(() => { this._gtClock(); this._gtSeats(); this._gtStudyTick(); }, 1000);
            H().set(R('gatherMine/' + uid + '/' + id), { n: String(ST.meta.n || 'تجمع').slice(0, 40), at: Date.now() }).catch(() => {});
        },
        _gtPresent() { const now = this.trueNow ? this.trueNow() : Date.now(); return Object.keys(ST.members).filter((u) => u === this.authUid || now - (ST.members[u].at || 0) < GONE); },
        // a seat no one present is using (mine if I already have one)
        _gtMySeat() {
            if (!ST) return 0; const me = ST.members[this.authUid], present = this._gtPresent().filter((u) => u !== this.authUid);
            const taken = new Set(present.map((u) => ST.members[u].s));
            if (me && Number.isInteger(me.s) && me.at && !taken.has(me.s)) return me.s;
            for (let i = 0; i < SEATS; i++) if (!taken.has(i)) return i;
            return 0;
        },
        _gtSeats() {
            if (!ST || !ST.room) return;
            const present = this._gtPresent(), used = new Set(), list = [];
            present.sort((a, b) => (a === this.authUid ? -1 : b === this.authUid ? 1 : 0)).forEach((u) => {
                const m = ST.members[u]; let s = u === this.authUid ? this._gtMySeat() : m.s;
                if (used.has(s) || !Number.isInteger(s)) { s = [...Array(SEATS).keys()].find((i) => !used.has(i)); if (s == null) return; }
                used.add(s); list.push({ uid: u, name: m.n || 'طالب', char: u === this.authUid ? this._gtChar() : m.c, seat: s, me: u === this.authUid, mins: m.mins || 0 });
            });
            ST.room.setMembers(list);
            const sub = document.getElementById('gtSub'); if (sub) sub.textContent = `# ${spaced(ST.id)} · ${list.length} ${list.length === 1 ? 'داخل' : 'داخلين'}`;
        },
        // name tags, bubbles and reactions follow the heads
        _gtTags() {
            if (!ST || !ST.room) return; const box = document.getElementById('gtTags'); if (!box) return;
            const now = Date.now(), tags = ST.room.tags();
            let html = '';
            tags.forEach((t) => {
                if (!t.vis) return;
                html += `<span class="gt-tag${t.m.me ? ' me' : ''}" style="transform:translate(${t.x.toFixed(1)}px,${t.y.toFixed(1)}px) translate(-50%,-100%)">${esc(t.m.name.split(' ')[0])}${t.loading ? ' <i>…</i>' : ''}</span>`;
                const b = ST.bubbles[t.uid]; if (b && now - b.at < 6500) html += `<span class="gt-bub" style="transform:translate(${t.x.toFixed(1)}px,${(t.y - 26).toFixed(1)}px) translate(-50%,-100%)">${esc(b.t)}</span>`;
                ST.rx.filter((r) => r.u === t.uid && now - r.at < 2200).forEach((r) => { const k = (now - r.at) / 2200; html += `<span class="gt-fl" style="transform:translate(${(t.x + r.dx).toFixed(1)}px,${(t.y - 30 - k * 90).toFixed(1)}px) translate(-50%,-100%) scale(${(0.7 + k * 0.5).toFixed(2)});opacity:${(1 - k).toFixed(2)}">${RX[r.e] || ''}</span>`; });
            });
            ST.rx = ST.rx.filter((r) => now - r.at < 2200);
            if (box._h !== html) { box.innerHTML = html; box._h = html; }
        },
        _gtBubble(u, t) { if (!ST) return; ST.bubbles[u] = { t: String(t).slice(0, 80), at: Date.now() }; if (ST.room) ST.room.glance(u); },
        _gtFloat(u, e) { if (ST) ST.rx.push({ u, e, at: Date.now(), dx: (Math.random() - 0.5) * 30 }); },
        gtSend() {
            const inp = document.getElementById('gtMsg'); if (!ST || !inp) return; const t = inp.value.trim().slice(0, 300); if (!t) return;
            inp.value = ''; const key = newKey(); ST.seen[key] = 1; this._gtBubble(this.authUid, t);
            H().set(R('gather/' + ST.id + '/ch/' + key), { u: this.authUid, n: this._gtName(), t, at: Date.now() }).catch(() => this.showToast('ما انرسلت'));
        },
        gtReact(e) {
            if (!ST || !RX[e]) return; const now = Date.now(); if (now - (ST.lastRx || 0) < 700) return; ST.lastRx = now;
            const key = newKey(), r = R('gather/' + ST.id + '/rx/' + key);
            H().set(r, { u: this.authUid, e, at: now }).then(() => setTimeout(() => H().remove(r).catch(() => {}), 12000)).catch(() => {});
        },
        gtShareIn() { if (!ST) return; if (!ST.k) { this.showToast('رقم التجمع ' + ST.id); return; } this._gtShowCode(ST.id, ST.k, ST.meta.n || 'تجمع'); },
        // ---------- the shared timer ----------
        gtTimerSheet() {
            const on = ST && ST.tm && ST.tm.run && ST.tm.end > Date.now();
            this._gtSheet(`<h3>المؤقت المشترك</h3><p class="gt-s">يشتغل للكل بنفس الوكت، ويطلع على ساعة الغرفة</p>
                ${on ? '<button class="gt-btn sec" onclick="app.gtTimer(0)"><i data-lucide="square"></i>وقّف المؤقت</button>' : ''}
                <div class="gt-tms">${[25, 45, 60, 90].map((m) => `<button class="gt-tmb" onclick="app.gtTimer(${m})"><b>${m}</b><small>دقيقة</small></button>`).join('')}</div>`);
        },
        gtTimer(min) {
            this._gtCloseSheet(); if (!ST) return; const now = Date.now();
            const v = min ? { end: now + min * 60000, dur: min * 60000, by: this.authUid, run: true } : { end: now, dur: (ST.tm && ST.tm.dur) || 1500000, by: this.authUid, run: false };
            H().set(R('gather/' + ST.id + '/tm'), v).then(() => { const key = newKey(); return H().set(R('gather/' + ST.id + '/ch/' + key), { u: this.authUid, n: this._gtName(), t: min ? `⏱ شغّلت المؤقت ${min} دقيقة، يلا نركز` : '⏹ وقّفت المؤقت', at: now }); }).catch(() => this.showToast('ما صار، حاول مرة ثانية'));
        },
        _gtTimerOn() { return !!(ST && ST.tm && ST.tm.run && ST.tm.end > Date.now()); },
        _gtClock() {
            if (!ST || !ST.room) return;
            if (this._gtTimerOn()) ST.room.setClock(clock(ST.tm.end - Date.now()), 'تركيز سوية');
            else if (ST.tm && ST.tm.run && ST.tm.end <= Date.now() && Date.now() - ST.tm.end < 8000) ST.room.setClock('00:00', 'خلص الوكت! 🎉');
            else ST.room.setClock('--:--', 'اضغط ⏱ وشغّل المؤقت');
        },
        // study time: while the shared timer runs and I am inside, my minutes add up; paid when it ends or I leave
        _gtStudyTick() { if (ST && this._gtTimerOn() && this.currentView === 'gatherView' && !document.hidden) ST.study += 1; else this._gtPay(); },
        _gtPay() {
            if (!ST || ST.study < 60) return; const min = Math.floor(ST.study / 60); ST.study -= min * 60;
            const cm = this._studyCredit ? this._studyCredit(min) : min; if (!cm) return;
            this.addPointsAtomic(cm).then(() => this.logDailyActivity({ points: cm, studySessions: 1, minutes: cm }));
            if (ST.mref) H().update(ST.mref, { mins: Math.min(1440, ((ST.members[this.authUid] || {}).mins || 0) + cm) }).catch(() => {});
            this.showToast(`+${cm} نقطة على ${cm} دقيقة دراسة بالتجمع`);
        },
        gtExit() { this._gtLeave(); this.gtOpen(); },
        _gtLeave(silent) {
            const s = ST; if (!s) return; this._gtPay(); ST = null;
            clearInterval(s.hb); clearInterval(s.tick); s.un.forEach((f) => { try { f(); } catch (e) {} });
            try { if (s.mref) { H().onDisconnect(s.mref).cancel(); H().update(s.mref, { at: 0 }).catch(() => {}); } } catch (e) {}
            if (s.room) s.room.dispose();
            s.el.remove(); document.body.classList.remove('gt-on'); this._gtCloseSheet();
        },
        gtClose() { this._gtLeave(true); this._gtCloseSheet(); },
        _gtInside() { return !!ST; },
        _gtRoom() { return ST && ST.room; },
    });
})();
