// التحديات: study challenges with real prizes. The admin posts a challenge from the panel (admin.html, التحديات):
// "study 4 days in a row", "study 5 days this week", "study 20 hours" ... with a prize. The student joins, the
// progress is counted from the study minutes the app already keeps per day (userActivity/{uid}/{YYYY-MM-DD}.minutes:
// the study timer, focus mode, forest, war, garden ...), and once the goal is reached the student asks for the
// prize with an address and a phone number; the admin checks the study record, approves, and the win shows on the
// live winners' ticker for everyone. Data: chal, chalJoin, chalClaim, chalWins (see tools/rules.py).
// Loaded on demand by app._need('chal') when the page is opened from the sections menu (الأقسام).
(function () {
    const esc = (s) => escapeHtml(String(s == null ? '' : s));
    const https = (u) => (/^https:\/\/[^\s"'<>]+$/.test(String(u || '')) ? String(u) : '');
    const imgSrc = (u) => (/^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/.test(String(u || '')) ? u : https(u));
    const DAY = 86400000;
    const KIND = {
        streak: { ic: 'flame', name: 'أيام متواصلة', unit: (n) => n + (n === 1 ? ' يوم' : n === 2 ? ' يومين' : n <= 10 ? ' أيام' : ' يوم') + ' ورا بعض' },
        days: { ic: 'calendar-check', name: 'أيام دراسة', unit: (n) => n + (n === 1 ? ' يوم' : n === 2 ? ' يومين' : n <= 10 ? ' أيام' : ' يوم') + ' دراسة' },
        hours: { ic: 'timer', name: 'ساعات دراسة', unit: (n) => n + (n === 1 ? ' ساعة' : n === 2 ? ' ساعتين' : n <= 10 ? ' ساعات' : ' ساعة') + ' دراسة' },
    };
    const THEME = { fire: ['#F97316', '#DC2626'], ocean: ['#0EA5E9', '#4F46E5'], grape: ['#A855F7', '#DB2777'], mint: ['#10B981', '#0D9488'], sun: ['#F59E0B', '#EA580C'] };
    const themeOf = (c) => THEME[c.c] || THEME[c.k === 'hours' ? 'ocean' : c.k === 'days' ? 'mint' : 'fire'];
    const ST = { new: ['وصل طلبك، ننتظر نراجع دراستك', 'hourglass', 'wait'], approved: ['مبروك! انقبل طلبك وراح نتواصل وياك', 'badge-check', 'ok'], sent: ['جائزتك بالطريق إلك', 'truck', 'ok'], done: ['وصلتك الجائزة، بالعافية', 'gift', 'ok'], rejected: ['انرفض الطلب', 'circle-x', 'no'] };
    const GOVS = ['بغداد', 'البصرة', 'نينوى', 'أربيل', 'السليمانية', 'دهوك', 'حلبجة', 'كركوك', 'الأنبار', 'صلاح الدين', 'ديالى', 'بابل', 'كربلاء', 'النجف', 'واسط', 'القادسية', 'ذي قار', 'ميسان', 'المثنى'];
    const pad = (n) => String(n).padStart(2, '0');
    const dKey = (t) => { const d = new Date(t); return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); };
    const dStart = (t) => { const d = new Date(t); d.setHours(0, 0, 0, 0); return d.getTime(); };
    const num = (n) => Math.round(Number(n) || 0).toLocaleString('en-US');
    const first = (n) => String(n || 'طالب').trim().split(/\s+/)[0].slice(0, 20);
    const digits = (v) => String(v || '').replace(/[٠-٩]/g, (d) => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/[۰-۹]/g, (d) => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d)).replace(/\D/g, '');
    const phoneOf = (v) => { let d = digits(v); if (d.startsWith('00964')) d = d.slice(5); else if (d.startsWith('964')) d = d.slice(3); if (d.length === 10 && d[0] === '7') d = '0' + d; return /^07\d{9}$/.test(d) ? d : ''; };
    const left = (e) => {
        const ms = Number(e) - Date.now();
        if (!(ms > 0)) return '';
        const d = Math.floor(ms / DAY), h = Math.floor((ms % DAY) / 3600000);
        return d >= 2 ? 'باقي ' + d + ' أيام' : d === 1 ? 'باقي يوم و' + h + ' ساعة' : h >= 1 ? 'باقي ' + h + ' ساعة' : 'باقي دقايق';
    };

    const dayW = (n) => (n === 1 ? 'يوم واحد' : n === 2 ? 'يومين' : n <= 10 ? n + ' أيام' : n + ' يوم');
    const minW = (m) => (m % 60 === 0 ? (m === 60 ? 'ساعة' : m === 120 ? 'ساعتين' : m / 60 + ' ساعات') : m + ' دقيقة');
    // the goal in one plain sentence
    const goalOf = (c) => {
        const n = Number(c.n) || 0, m = Math.max(1, Number(c.m) || 30);
        if (c.k === 'hours') return 'ادرس ' + (n === 1 ? 'ساعة' : n === 2 ? 'ساعتين' : n <= 10 ? n + ' ساعات' : n + ' ساعة') + ' بالتطبيق';
        if (c.k === 'days') return 'ادرس ' + dayW(n) + '، كل يوم ' + minW(m) + ' (مو لازم ورا بعض)';
        return 'ادرس ' + dayW(n) + ' ورا بعض، كل يوم ' + minW(m);
    };

    Object.assign(app, {
        // ---------- data ----------
        _chState() {
            if (!this._ch) this._ch = { list: [], wins: [], joins: {}, claims: {}, act: {}, loaded: false, wl: false };
            return this._ch;
        },
        _chListen() {
            const s = this._chState();
            if (s.on || !window.firebaseDb) return;
            s.on = true;
            const { ref, onValue, query, limitToLast } = window.firebaseDbHelpers;
            onValue(ref(window.firebaseDb, 'chal'), (snap) => {
                const v = snap.val() || {};
                s.list = Object.keys(v).map((id) => Object.assign({ id }, v[id])).filter((c) => c && c.t && !c.h && KIND[c.k])
                    .sort((a, b) => (Number(a.o) || 0) - (Number(b.o) || 0) || (Number(b.at) || 0) - (Number(a.at) || 0));
                s.loaded = true;
                this._chClaimsListen();
                this._chRefresh();
            }, () => { s.loaded = true; this._chRefresh(); });
            const wq = query ? query(ref(window.firebaseDb, 'chalWins'), limitToLast(40)) : ref(window.firebaseDb, 'chalWins');
            onValue(wq, (snap) => {
                const v = snap.val() || {};
                s.wins = Object.keys(v).map((k) => v[k]).filter((w) => w && w.n).sort((a, b) => (Number(b.at) || 0) - (Number(a.at) || 0));
                s.wl = true;
                this._chRefresh();
            }, () => {});
            this._chUserListen();
        },
        // what needs the student's account: who joined (signed in only), the student's claims and study days
        _chUserListen() {
            const s = this._chState();
            if (!this.isLoggedIn || !this.authUid || !window.firebaseDb || s.uid === this.authUid) return;
            s.uid = this.authUid;
            const { ref, onValue } = window.firebaseDbHelpers;
            if (s.offJ) s.offJ();
            s.offJ = onValue(ref(window.firebaseDb, 'chalJoin'), (snap) => { s.joins = snap.val() || {}; this._chRefresh(); }, () => {});
            if (s.offA) s.offA();
            // the study minutes of each day, live: a session that ends anywhere in the app moves the bars here
            s.offA = onValue(ref(window.firebaseDb, 'userActivity/' + this.authUid), (snap) => { s.act = snap.val() || {}; s.al = true; this._chRefresh(); }, () => {});
            s.claimOff = {};
            this._chClaimsListen();
        },
        _chClaimsListen() {
            const s = this._chState();
            if (!s.claimOff || !this.authUid) return;
            const { ref, onValue } = window.firebaseDbHelpers;
            s.list.forEach((c) => {
                if (s.claimOff[c.id]) return;
                s.claimOff[c.id] = onValue(ref(window.firebaseDb, 'chalClaim/' + c.id + '/' + this.authUid), (snap) => { s.claims[c.id] = snap.val(); this._chRefresh(); }, () => {});
            });
        },
        _chRefresh() {
            clearTimeout(this._chT);
            this._chT = setTimeout(() => {
                if (this.currentView === 'chalView') this._chRender();
                const s = this._ch;
                if (s && s.open && document.getElementById('chSheet')) this.chShow(s.open, true);
            }, 60);
        },
        _chMine(id) { const s = this._ch; return s && this.authUid && s.joins[id] && s.joins[id][this.authUid]; },
        _chCount(id) { const j = (this._ch && this._ch.joins[id]) || {}, k = Object.keys(j); return { joined: k.length, won: k.filter((u) => j[u] && j[u].w).length }; },
        _chOver(c) { return Number(c.e) > 0 && Number(c.e) <= Date.now(); },
        _chSoon(c) { return Number(c.s) > Date.now(); },
        _chOut(c) { return Number(c.q) > 0 && this._chCount(c.id).won >= Number(c.q); },

        // The progress of one challenge from the study minutes per day, counted from the later of the challenge's
        // start and the day the student joined, up to today (or its end).
        // streak: the longest run of days in a row with at least m minutes; days: how many such days; hours: all the minutes.
        _chProg(c) {
            const s = this._ch, mine = this._chMine(c.id), act = (s && s.act) || {};
            const m = c.k === 'hours' ? 1 : Math.max(1, Number(c.m) || 30), goal = c.k === 'hours' ? Number(c.n) * 60 : Number(c.n);
            const from = dStart(Math.max(Number(c.s) || 0, mine ? Number(mine.at) || 0 : Date.now()));
            const today = dStart(Date.now()), endDay = Number(c.e) > 0 ? Math.min(today, dStart(Number(c.e))) : today;
            const days = [];
            for (let t = from; t <= endDay && days.length < 400; t += DAY) {
                const k = dKey(t + 3 * 3600000);   // noon-ish, so a clock change never skips a day
                // every timer's live minutes (cm), or the finished sessions' minutes, whichever is larger
                days.push({ k, t, min: Math.max(0, Number(act[k] && act[k].minutes) || 0, Number(act[k] && act[k].cm) || 0) });
            }
            const todayMin = days.length && days[days.length - 1].k === dKey(today + 3 * 3600000) ? days[days.length - 1].min : 0;
            const todayK = dKey(today + 3 * 3600000);
            let val = 0, lost = false, lostDay = '';
            if (c.k === 'hours') val = days.reduce((a, d) => a + d.min, 0);
            else if (c.k === 'days') val = days.filter((d) => d.min >= m).length;
            else {
                // days in a row: a day without enough study (before today) loses the challenge. The first day is forgiven
                // when it is not met (the student may have joined late in the evening): the run then starts the next day.
                const i0 = days.length > 1 && days[0].min < m && days[0].k !== todayK ? 1 : 0;
                for (let i = i0; i < days.length && val < goal; i++) {
                    const d = days[i];
                    if (d.min >= m) val++;
                    else if (d.k !== todayK) { lost = true; lostDay = d.k; break; }
                }
            }
            const done = val >= goal;
            if (done) lost = false;
            if (done) val = Math.max(val, goal);
            // the dots of a streak / days challenge: the last `goal` days, plus the days still to come
            let dots = [];
            if (c.k !== 'hours' && !lost) for (let i = 0; i < goal; i++) dots.push(done || i < val ? 'on' : i === val && todayMin < m ? 'now' : 'off');
            return { done, val, goal, pct: Math.max(0, Math.min(100, Math.round((val / goal) * 100))), m, todayMin, dots, lost, lostDay, joined: !!mine };
        },
        _chValText(c, p) {
            if (c.k === 'hours') { const h = Math.floor(p.val / 60), mm = p.val % 60; return (h ? h + ' ساعة' : '') + (h && mm ? ' و' : '') + (mm || !h ? mm + ' دقيقة' : '') + ' من ' + c.n + ' ساعة'; }
            return p.val + ' من ' + c.n + (c.k === 'streak' ? ' أيام ورا بعض' : ' أيام');
        },

        // ---------- the page ----------
        goToChallenges() {
            this.switchView('chalView');
            this.chOpen();
        },
        chOpen() {
            this._chListen();
            this._chUserListen();
            this._chRender();
        },
        _chRender() {
            const box = document.getElementById('chBody');
            if (!box) return;
            const s = this._chState();
            if (!s.loaded) { box.innerHTML = '<div class="ch-load"><i></i><i></i><i></i></div>'; return; }
            const live = s.list.filter((c) => !this._chOver(c)), past = s.list.filter((c) => this._chOver(c));
            const mineDone = live.filter((c) => this._chMine(c.id) && !s.claims[c.id] && this._chProg(c).done).length;
            box.innerHTML = `
                <div class="ch-intro"><b>اربح جوائز بالدراسة</b><span>انضم لتحدي، ادرس بالتطبيق، والجائزة توصلك لباب البيت مجاناً.</span></div>
                ${s.wins.length ? this._chTicker(s.wins) : ''}
                ${!this.isLoggedIn ? `<button class="ch-login" onclick="app.goToAuth('login')"><i data-lucide="log-in"></i>سجّل دخولك حتى تنضم</button>` : ''}
                ${mineDone ? `<div class="ch-alert"><i data-lucide="party-popper"></i><span>كملت ${mineDone === 1 ? 'تحدي' : mineDone + ' تحديات'}! افتحه واستلم جائزتك</span></div>` : ''}
                ${live.length ? `<div class="ch-list">${live.map((c) => this._chCard(c)).join('')}</div>`
                    : `<div class="ch-empty"><span><i data-lucide="hourglass"></i></span><b>ماكو تحدي هسه</b><p>أول ما ننزل تحدي جديد راح تشوفه هنا.</p></div>`}
                ${past.length ? `<h3 class="ch-sec">تحديات خلصت</h3><div class="ch-list past">${past.slice(0, 6).map((c) => this._chCard(c)).join('')}</div>` : ''}
                <details class="ch-how">
                    <summary><i data-lucide="info"></i>شلون تشتغل؟<i data-lucide="chevron-down" class="ch-how-a"></i></summary>
                    <ol>
                        <li>اضغط <b>انضم</b> على التحدي.</li>
                        <li>ادرس بالتطبيق (المؤقت، وضع التركيز، الغابة...) والدقائق تنحسب وحدها.</li>
                        <li>من تكمّل يطلع زر <b>استلم جائزتك</b>، نراجع دراستك ونوصلها إلك.</li>
                    </ol>
                </details>`;
            lucide.createIcons();
            this._chTickerGo();
        },
        // the winners' ticker: a live, endless line of who reached a goal and what they won
        _chTicker(wins, small) {
            if (!wins || !wins.length) {
                return small ? '' : `<div class="ch-tk empty"><span class="ch-tk-l"><i data-lucide="sparkles"></i>الفائزين</span><div class="ch-tk-v"><span class="ch-tk-wait">أول فائز راح يطلع اسمه هنا... يمكن انت؟</span></div></div>`;
            }
            const item = (w) => `<span class="ch-tk-i"><i data-lucide="trophy"></i><b>${esc(first(w.n))}</b>${w.g ? `<em>من ${esc(w.g)}</em>` : ''} حقق «${esc(w.t)}» وفاز بـ <b class="pz">${esc(w.p)}</b></span>`;
            const row = wins.slice(0, 20).map(item).join('<span class="ch-tk-sep">✦</span>');
            return `<div class="ch-tk${small ? ' sm' : ''}"><span class="ch-tk-l"><span class="ch-tk-dot"></span>${small ? 'فازوا' : 'الفائزين'}</span><div class="ch-tk-v"><div class="ch-tk-t">${row}<span class="ch-tk-sep">✦</span>${row}<span class="ch-tk-sep">✦</span></div></div></div>`;
        },
        // the same speed whatever the length (about 60 px a second)
        _chTickerGo() {
            document.querySelectorAll('.ch-tk-t').forEach((t) => { const w = t.scrollWidth / 2; t.style.animationDuration = Math.max(14, Math.round(w / 55)) + 's'; });
        },
        _chCard(c) {
            const [a, b] = themeOf(c), pic = imgSrc(c.img), over = this._chOver(c), soon = this._chSoon(c), out = this._chOut(c);
            const p = this._chProg(c), cnt = this._chCount(c.id), cl = this._ch.claims[c.id], rest = Math.max(0, Number(c.q) - cnt.won);
            const tag = over ? '<span class="ch-tag gray">خلص</span>' : soon ? `<span class="ch-tag">يبدي ${new Date(Number(c.s)).toLocaleDateString('ar-IQ', { day: 'numeric', month: 'long' })}</span>` : c.e ? `<span class="ch-tag"><i data-lucide="clock"></i>${left(c.e)}</span>` : '';
            let act;
            if (cl) act = `<span class="ch-st ${ST[cl.st] ? ST[cl.st][2] : 'wait'}"><i data-lucide="${ST[cl.st] ? ST[cl.st][1] : 'hourglass'}"></i>${ST[cl.st] ? ST[cl.st][0] : ''}</span>`;
            else if (p.joined && p.lost && !over) act = `<div class="ch-lost"><i data-lucide="heart-crack"></i>خسرت التحدي: فاتك يوم بدون دراسة</div><button class="ch-btn" onclick="event.stopPropagation(); app.chRestart(${jsArg(c.id)})">ابدأ من جديد</button>`;
            else if (p.joined && p.done && !over) act = `<button class="ch-btn win" onclick="event.stopPropagation(); app.chClaim(${jsArg(c.id)})"><i data-lucide="gift"></i>استلم جائزتك</button>`;
            else if (p.joined) act = `<div class="ch-prog"><div class="ch-bar"><i style="width:${p.pct}%"></i></div><small>تقدمك: ${esc(this._chValText(c, p))}</small></div>`;
            else if (over) act = '';
            else act = `<button class="ch-btn" ${out || soon ? 'disabled' : ''} onclick="event.stopPropagation(); app.chJoin(${jsArg(c.id)})">${out ? 'خلصت الجوائز' : soon ? 'قريباً' : 'انضم للتحدي'}</button>`;
            return `<article class="ch-card${over ? ' over' : ''}${p.done && p.joined ? ' done' : ''}" style="--a:${a};--b:${b}" onclick="app.chShow(${jsArg(c.id)})">
                <div class="ch-pz">${pic ? `<img src="${esc(pic)}" alt="${esc(c.p)}" loading="lazy">` : `<span class="ch-pz-ic"><i data-lucide="gift"></i></span>`}${tag}</div>
                <div class="ch-body">
                    <small class="ch-lbl">الجائزة</small>
                    <h3>${esc(c.p)}</h3>
                    <p class="ch-goal"><i data-lucide="target"></i>${esc(goalOf(c))}</p>
                    ${act}
                    ${Number(c.q) > 0 && !over && !cl ? `<small class="ch-left">${rest ? (rest === 1 ? 'باقي جائزة وحدة بس' : 'باقي ' + num(rest) + ' جوائز') + '، الأسرع ياخذها' : 'خلصت الجوائز'}</small>` : ''}
                </div>
            </article>`;
        },

        // ---------- one challenge ----------
        chShow(id, quiet) {
            const s = this._chState(), c = s.list.find((x) => x.id === id);
            if (!c) return;
            s.open = id;
            const [a, b] = themeOf(c), K = KIND[c.k], pic = imgSrc(c.img), p = this._chProg(c), cnt = this._chCount(id), cl = s.claims[id], over = this._chOver(c), soon = this._chSoon(c), out = this._chOut(c);
            const R = 58, L = 2 * Math.PI * R, off = L * (1 - p.pct / 100);
            const todayPct = Math.min(100, Math.round((p.todayMin / p.m) * 100));
            let main;
            if (!this.isLoggedIn) main = `<button class="ch-cta" onclick="app.chClose(); app.goToAuth('login')"><i data-lucide="log-in"></i>سجّل دخولك حتى تنضم</button>`;
            else if (cl) main = `<div class="ch-claim-st ${ST[cl.st] ? ST[cl.st][2] : 'wait'}"><i data-lucide="${ST[cl.st] ? ST[cl.st][1] : 'hourglass'}"></i><div><b>${ST[cl.st] ? ST[cl.st][0] : ''}</b>${cl.msg ? `<p>${esc(cl.msg)}</p>` : ''}<small>${esc(cl.gov)} · ${esc(cl.dist)} · <span dir="ltr">${esc(cl.phone)}</span></small></div></div>
                ${cl.st === 'new' ? `<button class="ch-link" onclick="app.chUnclaim(${jsArg(id)})">ألغي الطلب</button>` : ''}`;
            else if (p.joined && p.lost && !over) main = `<div class="ch-claim-st no"><i data-lucide="heart-crack"></i><div><b>خسرت التحدي</b><p>يوم ${esc(new Date(p.lostDay + 'T12:00:00').toLocaleDateString('ar-IQ', { weekday: 'long', day: 'numeric', month: 'long' }))} ما درست ${esc(minW(p.m))}. بالتحدي هذا لازم تدرس كل يوم بدون ما يفوتك يوم.</p></div></div><button class="ch-cta" onclick="app.chRestart(${jsArg(id)})"><i data-lucide="rotate-ccw"></i>ابدأ من جديد من اليوم</button>`;
            else if (p.joined && p.done) main = `<button class="ch-cta win" onclick="app.chClaim(${jsArg(id)})"><i data-lucide="gift"></i>استلم جائزتك</button>`;
            else if (p.joined && !over) main = `<button class="ch-cta" onclick="app.chClose(); app.goToStudyTimer()"><i data-lucide="play"></i>ابدأ الدراسة هسه</button><button class="ch-link" onclick="app.chLeave(${jsArg(id)})">انسحب من التحدي</button>`;
            else if (!p.joined && !over) main = `<button class="ch-cta" ${out || soon ? 'disabled' : ''} onclick="app.chJoin(${jsArg(id)})">${out ? 'خلصت الجوائز' : soon ? 'يبدي قريباً' : 'انضم للتحدي'}</button>`;
            else main = `<div class="ch-claim-st no"><i data-lucide="flag"></i><div><b>التحدي خلص</b><small>${num(cnt.won)} فازوا من ${num(cnt.joined)} مشارك</small></div></div>`;
            const html = `<div class="ch-sh-top" style="--a:${a};--b:${b}">
                    ${pic ? `<img src="${esc(pic)}" alt="${esc(c.p)}">` : `<span class="ch-pz-ic"><i data-lucide="gift"></i></span>`}
                    <button class="ch-x" onclick="app.chClose()" aria-label="سد"><i data-lucide="x"></i></button>
                </div>
                <div class="ch-sh-in" style="--a:${a};--b:${b}">
                    <div class="ch-sh-h"><small class="ch-lbl">الجائزة</small><h2>${esc(c.p)}</h2><p class="ch-goal"><i data-lucide="target"></i>${esc(goalOf(c))}</p></div>
                    ${p.joined && !p.lost ? `<div class="ch-big">
                        <div class="ch-ring big${p.done ? ' done' : ''}"><svg viewBox="0 0 140 140"><defs><linearGradient id="chG" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${a}"/><stop offset="1" stop-color="${b}"/></linearGradient></defs><circle cx="70" cy="70" r="${R}" class="bg"/><circle cx="70" cy="70" r="${R}" class="fg" stroke="url(#chG)" stroke-dasharray="${L.toFixed(1)}" stroke-dashoffset="${off.toFixed(1)}"/></svg><div><b>${p.pct}%</b><small>${p.done ? 'كملت!' : 'تقدمك'}</small></div></div>
                        <div class="ch-big-r">
                            <b>${esc(this._chValText(c, p))}</b>
                            ${c.k !== 'hours' && !p.done ? `<div class="ch-today"><span>اليوم: ${num(p.todayMin)} من ${num(p.m)} دقيقة</span><div class="ch-bar"><i style="width:${todayPct}%"></i></div><small>${p.todayMin >= p.m ? '✅ يوم اليوم انحسب، كمّل باچر' : 'باقي ' + num(p.m - p.todayMin) + ' دقيقة حتى ينحسب اليوم'}</small></div>` : ''}
                            ${c.k === 'hours' && !p.done ? `<small class="ch-hint">باقي ${num(Math.ceil((p.goal - p.val) / 60))} ساعة تقريباً</small>` : ''}
                        </div>
                    </div>
                    ${p.dots.length ? `<div class="ch-days">${p.dots.map((d, i) => `<span class="${d}"><i>${d === 'on' ? '✓' : i + 1}</i><small>${d === 'now' ? 'اليوم' : 'يوم ' + (i + 1)}</small></span>`).join('')}</div>` : ''}` : ''}
                    ${main}
                    <ul class="ch-info-l">
                        ${c.e ? `<li><i data-lucide="clock"></i>${over ? 'خلص التحدي' : 'ينتهي ' + new Date(Number(c.e)).toLocaleDateString('ar-IQ', { weekday: 'long', day: 'numeric', month: 'long' }) + ' (' + left(c.e) + ')'}</li>` : ''}
                        ${Number(c.q) > 0 ? `<li><i data-lucide="gift"></i>${Math.max(0, Number(c.q) - cnt.won) ? 'باقي ' + num(Math.max(0, Number(c.q) - cnt.won)) + ' من ' + num(c.q) + ' جوائز، الأسرع ياخذها' : 'خلصت الجوائز'}</li>` : ''}
                        ${cnt.joined ? `<li><i data-lucide="users"></i>${num(cnt.joined)} طالب مشارك${cnt.won ? '، ' + num(cnt.won) + ' وصلوا للهدف' : ''}</li>` : ''}
                        ${c.k === 'streak' ? `<li><i data-lucide="alert-triangle"></i>إذا فاتك يوم ما درست بيه ${esc(minW(Math.max(1, Number(c.m) || 30)))}، تخسر التحدي.</li>` : ''}
                        <li><i data-lucide="timer"></i>كل المؤقتات تنحسب وتنجمع: المؤقت، وضع التركيز، الغابة، حرب المحافظات، شجرتي، الرحلة، يوتيوب دراسة. حتى لو وكفت المؤقت بالنص، الدقايق اللي درستها تنحسب.</li>
                        <li><i data-lucide="shield-check"></i>نراجع سجل دراستك قبل ما نرسل الجائزة.</li>
                    </ul>
                    ${c.d ? `<div class="ch-desc">${esc(c.d).replace(/\n/g, '<br>')}</div>` : ''}
                    ${c.t && c.t !== c.p ? `<p class="ch-note">${esc(c.t)}</p>` : ''}
                </div>`;
            let el = document.getElementById('chSheet');
            if (el && quiet) { el.querySelector('.ch-panel').innerHTML = html; lucide.createIcons(); return; }
            this.chClose(true);
            el = document.createElement('div');
            el.id = 'chSheet'; el.className = 'ch-sheet';
            el.innerHTML = `<div class="ch-panel" role="dialog">${html}</div>`;
            el.addEventListener('click', (e) => { if (e.target === el) this.chClose(); });
            document.body.appendChild(el);
            lucide.createIcons();
            requestAnimationFrame(() => el.classList.add('in'));
            if (p.done && p.joined && !cl) this._chConfetti();
        },
        chClose(now) {
            const el = document.getElementById('chSheet');
            if (this._ch) this._ch.open = null;
            if (!el) return;
            if (now) { el.remove(); return; }
            el.classList.remove('in');
            setTimeout(() => el.remove(), 260);
        },

        async chJoin(id) {
            if (!this.isLoggedIn || !this.authUid) { this.showToast('سجّل دخولك حتى تنضم'); this.goToAuth('login'); return; }
            const s = this._chState(), c = s.list.find((x) => x.id === id);
            if (!c || this._chOver(c) || this._chSoon(c) || this._chMine(id)) return;
            const { ref, set, serverTimestamp } = window.firebaseDbHelpers;
            const g = (this.currentUser && this.currentUser.governorate) || '', rec = { at: serverTimestamp() };
            if (GOVS.includes(g)) rec.g = g;
            try {
                await set(ref(window.firebaseDb, 'chalJoin/' + id + '/' + this.authUid), rec);
                s.joins[id] = Object.assign({}, s.joins[id], { [this.authUid]: { at: Date.now() } });
                try { navigator.vibrate && navigator.vibrate(30); } catch (e) {}
                this.showToast('انضميت للتحدي! يلا نبدي 💪');
                this.chShow(id);
            } catch (e) { this.showToast('ما كدرنا نضمك، تأكد من النت وحاول'); }
        },
        async chLeave(id) {
            if (!(await this.ask({ icon: 'log-out', title: 'تنسحب من التحدي؟', text: 'تقدمك يبقى محسوب من دراستك، بس تطلع من المشاركين.', ok: 'انسحب', cancel: 'لا، أكمل' }))) return;
            const { ref, set } = window.firebaseDbHelpers;
            try { await set(ref(window.firebaseDb, 'chalJoin/' + id + '/' + this.authUid), null); this.chClose(); this.showToast('انسحبت من التحدي'); } catch (e) { this.showToast('ما صار، حاول مرة ثانية'); }
        },

        // lost a days-in-a-row challenge: join again, counted from today
        async chRestart(id) {
            if (!(await this.ask({ icon: 'rotate-ccw', title: 'تبدي التحدي من جديد؟', text: 'العداد يرجع صفر ويبدي من اليوم.', ok: 'ابدأ', cancel: 'لا' }))) return;
            const { ref, set } = window.firebaseDbHelpers;
            try {
                await set(ref(window.firebaseDb, 'chalJoin/' + id + '/' + this.authUid), null);
                const s = this._chState(); if (s.joins[id]) delete s.joins[id][this.authUid];
                await this.chJoin(id);
            } catch (e) { this.showToast('ما صار، حاول مرة ثانية'); }
        },

        // ---------- the prize ----------
        chClaim(id) {
            const s = this._chState(), c = s.list.find((x) => x.id === id);
            if (!c || !this.authUid) return;
            const p = this._chProg(c);
            if (!p.done) return this.showToast('بعدك ما كملت التحدي');
            if (this._chOut(c)) return this.showToast('خلصت الجوائز، الأسرع فاز 😔');
            let d = {};
            try { d = JSON.parse(localStorage.getItem('iniAddr') || '{}') || {}; } catch (e) {}
            const u = this.currentUser || {}, gov = d.gov || u.governorate || '', phone = d.phone || u.phone || '';
            const [a, b] = themeOf(c);
            this.chShow(id);
            const el = document.getElementById('chSheet');
            if (!el) return;
            el.querySelector('.ch-panel').innerHTML = `<div class="ch-form" style="--a:${a};--b:${b}">
                <div class="ch-form-h"><button class="ch-x in" onclick="app.chShow(${jsArg(id)}, true)" aria-label="رجوع"><i data-lucide="chevron-right"></i></button><b>وين نوصلك الجائزة؟</b><span></span></div>
                <div class="ch-won"><span><i data-lucide="trophy"></i></span><div><b>${esc(c.p)}</b><small>جائزة «${esc(c.t)}»</small></div></div>
                <label class="ch-f"><span><i data-lucide="map"></i>المحافظة</span><select id="chGov"><option value="">اختار محافظتك</option>${GOVS.map((g) => `<option ${g === gov ? 'selected' : ''}>${esc(g)}</option>`).join('')}</select></label>
                <label class="ch-f"><span><i data-lucide="building-2"></i>القضاء</span><input id="chDist" maxlength="60" value="${esc(d.dist || '')}" placeholder="مثلاً: الكرخ، الزبير"></label>
                <label class="ch-f"><span><i data-lucide="map-pin"></i>أقرب نقطة دالة</span><input id="chNear" maxlength="150" value="${esc(d.near || '')}" placeholder="مثلاً: قرب جامع الرحمن"></label>
                <label class="ch-f"><span><i data-lucide="phone"></i>رقم الهاتف</span><input id="chPhone" type="tel" dir="ltr" inputmode="tel" maxlength="20" value="${esc(phone)}" placeholder="07XX XXX XXXX"></label>
                <p class="ch-rule"><i data-lucide="shield-check"></i>معلوماتك تشوفها الإدارة بس حتى توصلك الجائزة.</p>
                <button class="ch-cta win" id="chSend" onclick="app.chSend(${jsArg(id)})"><i data-lucide="send"></i>أرسل الطلب</button>
            </div>`;
            lucide.createIcons();
        },
        async chSend(id) {
            const s = this._chState(), c = s.list.find((x) => x.id === id), v = (k) => String((document.getElementById(k) || {}).value || '').trim();
            if (!c || this._chBusy) return;
            const gov = v('chGov'), dist = v('chDist'), near = v('chNear'), phone = phoneOf(v('chPhone'));
            if (!gov) return this.showToast('اختار محافظتك');
            if (dist.length < 2) return this.showToast('اكتب القضاء');
            if (near.length < 3) return this.showToast('اكتب أقرب نقطة دالة');
            if (!phone) return this.showToast('رقم الهاتف لازم يكون 11 رقم ويبدي بـ 07');
            try { localStorage.setItem('iniAddr', JSON.stringify({ gov, dist, near, phone })); } catch (e) {}
            const p = this._chProg(c), mine = this._chMine(id);
            if (!p.done || !mine) return;
            this._chBusy = true;
            const b = document.getElementById('chSend'); if (b) { b.disabled = true; b.innerHTML = '<span class="ch-spin"></span>جاي يرسل...'; }
            const { ref, update, serverTimestamp } = window.firebaseDbHelpers, uid = this.authUid;
            try {
                await update(ref(window.firebaseDb), {
                    ['chalClaim/' + id + '/' + uid]: { at: serverTimestamp(), n: String((this.currentUser && this.currentUser.fullName) || 'طالب').slice(0, 60), phone, gov, dist: dist.slice(0, 60), near: near.slice(0, 150), st: 'new', v: p.val },
                    ['chalJoin/' + id + '/' + uid]: Object.assign({ at: Number(mine.at), w: true }, mine.g ? { g: mine.g } : {}),
                });
                s.claims[id] = { st: 'new', gov, dist, near, phone };
                this._chBusy = false;
                this._chConfetti(true);
                try { navigator.vibrate && navigator.vibrate([30, 60, 40]); } catch (e) {}
                const el = document.getElementById('chSheet');
                if (el) {
                    el.querySelector('.ch-panel').innerHTML = `<div class="ch-yay"><div class="ch-yay-ic"><span class="r1"></span><span class="r2"></span><i data-lucide="trophy"></i></div><h2>مبروك يا بطل! 🎉</h2><p>وصل طلب جائزتك <b>${esc(c.p)}</b>. راح نراجع دراستك ونتواصل وياك على رقمك.</p><button class="ch-cta" onclick="app.chShow(${jsArg(id)}, true)">تمام</button></div>`;
                    lucide.createIcons();
                }
            } catch (e) {
                this._chBusy = false;
                if (b) { b.disabled = false; b.innerHTML = '<i data-lucide="send"></i>أرسل الطلب'; lucide.createIcons(); }
                this.showToast('ما وصل الطلب، تأكد من النت وحاول مرة ثانية');
            }
        },
        async chUnclaim(id) {
            if (!(await this.ask({ icon: 'undo-2', title: 'تلغي طلب الجائزة؟', ok: 'الغيه', cancel: 'خليه' }))) return;
            const s = this._chState(), mine = this._chMine(id), { ref, update } = window.firebaseDbHelpers, uid = this.authUid;
            try {
                await update(ref(window.firebaseDb), { ['chalClaim/' + id + '/' + uid]: null, ['chalJoin/' + id + '/' + uid]: Object.assign({ at: Number(mine && mine.at) }, mine && mine.g ? { g: mine.g } : {}) });
                s.claims[id] = null;
                this.chShow(id, true);
            } catch (e) { this.showToast('ما صار، حاول مرة ثانية'); }
        },

        _chConfetti(big) {
            const host = document.createElement('div');
            host.className = 'ch-conf';
            const cols = ['#F59E0B', '#EF4444', '#10B981', '#3B82F6', '#A855F7', '#EC4899'];
            host.innerHTML = Array.from({ length: big ? 70 : 40 }, (_, i) => `<i style="left:${Math.random() * 100}%;background:${cols[i % cols.length]};animation-delay:${(Math.random() * 0.6).toFixed(2)}s;animation-duration:${(1.8 + Math.random() * 1.4).toFixed(2)}s;transform:rotate(${Math.round(Math.random() * 360)}deg)"></i>`).join('');
            document.body.appendChild(host);
            setTimeout(() => host.remove(), 3600);
        },
    });
})();
