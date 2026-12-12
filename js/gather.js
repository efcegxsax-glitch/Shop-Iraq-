// تجمع دراسي: a student makes a study gathering and gets a 6-digit number and a 6-digit secret code to give friends;
// a friend types both and walks into the same 3D room (js/gather3d.js), sitting as the 3D anime character they chose.
// Inside: names over heads, a shared timer on the wall, a chat whose messages pop over the writer's head, reactions.
// Each gathering has its own look (sunset room, rainy night, café, winter snow), picked by its owner; each student picks
// the subject they study (their book's colour, shown under their name) and, on their own phone, calm sounds (rain, lo-fi,
// café) made live with WebAudio (no sound files). Loaded on demand by app._need('gather').
//
// gather/{id}/meta {n, o, at, th}        the room (its owner may rename it, change its look th, or delete it)
//            /m/{uid} {n, c, s, at, k, st, mins, sub}   a member: name, character, seat, heartbeat (0 when gone), the code, subject
//            /ch/{key} {u, n, t, at}      chat         /rx/{key} {u, e, at} reactions (short-lived)
//            /tm {end, dur, by, run}      the shared timer
// gatherKey/{id}  the secret code (only the owner reads it; the rules check a joiner's k against it)
// gatherMine/{uid}/{id} {n, at}           my gatherings, to go back with one tap
(function () {
    const esc = (s) => escapeHtml(String(s == null ? '' : s));
    const H = () => window.firebaseDbHelpers;
    const R = (p) => H().ref(window.firebaseDb, p);
    const SEATS = 6, HEART = 25000, GONE = 70000, CHAR_KEY = 'isp:gt:char', SUB_KEY = 'isp:gt:sub', SND_KEY = 'isp:gt:snd', VOL_KEY = 'isp:gt:vol';
    const RX = { heart: '❤️', fire: '🔥', clap: '👏', book: '📚', tea: '☕', star: '⭐' };
    const digits = (n) => { let s = ''; for (let i = 0; i < n; i++) s += Math.floor(Math.random() * 10); return s; };
    const clock = (ms) => { const s = Math.max(0, Math.round(ms / 1000)), m = Math.floor(s / 60); return String(m).padStart(2, '0') + ':' + String(s % 60).padStart(2, '0'); };
    const newKey = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
    const spaced = (s) => String(s).replace(/^(\d{3})(\d{3})$/, '$1 $2');
    let MOD = null, ST = null;
    const loadMod = () => MOD ? Promise.resolve(MOD) : import(new URL('js/gather3d.js?v=' + (window.APP_VER || '1'), document.baseURI).href).then((m) => (MOD = m));
    const webgl = () => { try { const c = document.createElement('canvas'); return !!(c.getContext('webgl2') || c.getContext('webgl')); } catch (e) { return false; } };
    // the characters (same list as js/gather3d.js, kept here so the lobby opens without the 3D code)
    // the looks and subjects (the 3D module has the same keys)
    const TH = { sunset: ['غرفة الغروب', '🌅', 'linear-gradient(160deg,#6a8fe0,#f5a6b0 55%,#ffc98a)'], rain: ['ليلة ممطرة', '🌧️', 'linear-gradient(160deg,#1d2433,#4a5670)'], cafe: ['كافيه', '☕', 'linear-gradient(160deg,#3a2846,#b87a45)'], snow: ['شتاء وثلج', '❄️', 'linear-gradient(160deg,#6f88ad,#dfe8f3)'] };
    const SUB = { math: ['رياضيات', '#3b82f6'], phys: ['فيزياء', '#8b5cf6'], chem: ['كيمياء', '#14b8a6'], bio: ['أحياء', '#22c55e'], ar: ['عربي', '#ef4444'], en: ['إنكليزي', '#ec4899'], isl: ['إسلامية', '#d4a017'] };
    const SNDS = { off: ['بلا صوت', 'volume-x'], rain: ['مطر', 'cloud-rain'], lofi: ['لو-فاي', 'music'], cafe: ['كافيه', 'coffee'] };
    const ls = (k, v) => { try { if (v === undefined) return localStorage.getItem(k); localStorage.setItem(k, v); } catch (e) {} return null; };
    const CH = [['Sendagaya_Shino', 'شينو'], ['Vivi', 'فيفي'], ['HairSample_Female', 'ميكا'], ['Sendagaya_Shibu', 'شيبو'], ['Victoria_Rubin', 'روبين'], ['Vita', 'فيتا'], ['HairSample_Male', 'ريو'], ['Sakurada_Fumiriya', 'فومي']];

    // ---------- calm sounds, made live (nothing to download) ----------
    const SND = { ctx: null, out: null, bus: null, cur: 'off', tm: [], vol: 0.6 };
    const AC = () => window.AudioContext || window.webkitAudioContext;
    function sndCtx() {
        if (!SND.ctx) { const A = AC(); if (!A) return null; SND.ctx = new A(); SND.out = SND.ctx.createGain(); SND.out.gain.value = SND.vol; SND.out.connect(SND.ctx.destination); }
        if (SND.ctx.state === 'suspended') SND.ctx.resume().catch(() => {});
        return SND.ctx;
    }
    const NB = {};
    function noise(kind, sec = 4) { // a looping noise buffer: white, pink or brown
        const c = SND.ctx, key = kind + sec; if (!NB[key]) {
            const n = Math.floor(c.sampleRate * sec), b = c.createBuffer(2, n, c.sampleRate);
            for (let ch = 0; ch < 2; ch++) { const d = b.getChannelData(ch); let l = 0, b0 = 0, b1 = 0, b2 = 0;
                for (let i = 0; i < n; i++) { const w = Math.random() * 2 - 1;
                    if (kind === 'brown') { l = (l + 0.02 * w) / 1.02; d[i] = l * 3.5; } else if (kind === 'pink') { b0 = 0.99765 * b0 + w * 0.099046; b1 = 0.963 * b1 + w * 0.2965164; b2 = 0.57 * b2 + w * 1.0526913; d[i] = (b0 + b1 + b2 + w * 0.1848) * 0.11; } else d[i] = w; } }
            NB[key] = b;
        }
        const s = c.createBufferSource(); s.buffer = NB[key]; s.loop = true; s.loopStart = Math.random() * sec * 0.5; return s;
    }
    const chain = (...n) => { for (let i = 0; i < n.length - 1; i++) n[i].connect(n[i + 1]); return n[n.length - 1]; };
    const filt = (type, f, q) => { const x = SND.ctx.createBiquadFilter(); x.type = type; x.frequency.value = f; if (q != null) x.Q.value = q; return x; };
    const gain = (v) => { const g = SND.ctx.createGain(); g.gain.value = v; return g; };
    const pan = (p) => { const c = SND.ctx; if (!c.createStereoPanner) return gain(1); const x = c.createStereoPanner(); x.pan.value = p; return x; };
    const later = (fn, ms) => { SND.tm.push(setTimeout(fn, ms)); };
    const every = (fn, ms) => { SND.tm.push(setInterval(fn, ms)); };
    // one short sound: noise through a filter, or a few sine partials, with a quick fade
    function hit(t, { f = 3000, q = 8, type = 'bandpass', v = 0.1, d = 0.05, p = 0, tones = null, to = SND.bus }) {
        const c = SND.ctx, g = c.createGain(); g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(v, t + 0.004); g.gain.exponentialRampToValueAtTime(0.0001, t + d); chain(g, pan(p), to);
        if (tones) tones.forEach(([fr, a]) => { const o = c.createOscillator(); o.frequency.value = fr; const og = gain(a); o.connect(og); og.connect(g); o.start(t); o.stop(t + d + 0.05); });
        else { const s = noise('white', 1); chain(s, filt(type, f, q), g); s.start(t, Math.random() * 0.5); s.stop(t + d + 0.05); }
    }
    const BUILD = {
        rain() {
            const c = SND.ctx, b = SND.bus;
            const hiss = noise('pink'); chain(hiss, filt('highpass', 450), filt('lowpass', 4200), gain(0.55), b); hiss.start();
            const body = noise('brown'); chain(body, filt('lowpass', 520), gain(0.7), b); body.start();
            const sw = gain(0.25), lfo = c.createOscillator(), lg = gain(0.12), sn = noise('pink'); lfo.frequency.value = 0.07; lfo.connect(lg); lg.connect(sw.gain); chain(sn, filt('bandpass', 1400, 0.6), sw, b); sn.start(); lfo.start(); SND.src.push(sn, lfo);
            const drip = () => { const t = c.currentTime + 0.02; hit(t, { f: 1800 + Math.random() * 3500, q: 10, v: 0.03 + Math.random() * 0.08, d: 0.03 + Math.random() * 0.05, p: Math.random() * 1.6 - 0.8 }); later(drip, 30 + Math.random() * 160); };
            drip();
            const plink = () => { const t = c.currentTime + 0.02, f = 900 + Math.random() * 1400; hit(t, { tones: [[f, 1], [f * 2.4, 0.3]], v: 0.025 + Math.random() * 0.03, d: 0.25, p: Math.random() * 1.4 - 0.7 }); later(plink, 400 + Math.random() * 1600); };
            later(plink, 600);
            [hiss, body].forEach((n) => SND.src.push(n));
        },
        lofi() {
            const c = SND.ctx, b = SND.bus, bpm = 72, beat = 60 / bpm, warm = filt('lowpass', 2600, 0.5); warm.connect(b);
            const echo = c.createDelay(1); echo.delayTime.value = beat * 0.75; const fb = gain(0.32), wet = gain(0.25); chain(echo, filt('lowpass', 1800), fb, echo); echo.connect(wet); wet.connect(warm);
            const vin = noise('pink'); chain(vin, filt('lowpass', 2500), gain(0.05), b); vin.start(); SND.src.push(vin);
            const wow = c.createOscillator(), wg = gain(5); wow.frequency.value = 0.45; wow.connect(wg); wow.start(); SND.src.push(wow);
            const hz = (m) => 440 * Math.pow(2, (m - 69) / 12);
            const PROG = [[53, 57, 60, 64], [52, 55, 59, 62], [50, 53, 57, 60], [48, 52, 55, 59]]; // Fmaj7 Em7 Dm7 Cmaj7
            const pad = (t, notes, dur) => notes.forEach((m, i) => [-6, 6].forEach((det) => {
                const o = c.createOscillator(); o.type = 'triangle'; o.frequency.value = hz(m); o.detune.value = det; wg.connect(o.detune);
                const g = c.createGain(); g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.045, t + 0.06 + i * 0.03); g.gain.exponentialRampToValueAtTime(0.012, t + dur * 0.8); g.gain.exponentialRampToValueAtTime(0.0001, t + dur + 0.3);
                chain(o, filt('lowpass', 1300), g, warm); g.connect(echo); o.start(t + i * 0.025); o.stop(t + dur + 0.4);
            }));
            const bass = (t, m, d) => { const o = c.createOscillator(); o.frequency.value = hz(m - 12); const g = c.createGain(); g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.28, t + 0.02); g.gain.exponentialRampToValueAtTime(0.0001, t + d); chain(o, g, warm); o.start(t); o.stop(t + d + 0.05); };
            const kick = (t) => { const o = c.createOscillator(), g = c.createGain(); o.frequency.setValueAtTime(115, t); o.frequency.exponentialRampToValueAtTime(42, t + 0.14); g.gain.setValueAtTime(0.75, t); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.38); chain(o, g, warm); o.start(t); o.stop(t + 0.4); };
            const keys = (t, m) => { const o = c.createOscillator(), g = c.createGain(); o.frequency.value = hz(m); g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.06, t + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, t + 1.1); chain(o, g, warm); g.connect(echo); o.start(t); o.stop(t + 1.2); };
            let step = 0, next = c.currentTime + 0.15;
            const run = () => {
                if (!SND.ctx || SND.cur !== 'lofi') return;
                while (next < c.currentTime + 0.25) {
                    const s16 = step % 16, bar = Math.floor(step / 16) % 4, ch = PROG[bar], sw = s16 % 2 ? beat * 0.09 : 0, t = next + sw;
                    if (s16 === 0) { pad(t, ch, beat * 4); bass(t, ch[0], beat * 1.6); }
                    if (s16 === 10) bass(t, ch[0] + (Math.random() < 0.5 ? 7 : 0), beat * 1.1);
                    if (s16 === 0 || s16 === 7 || (s16 === 10 && Math.random() < 0.5)) kick(t);
                    if (s16 === 4 || s16 === 12) hit(t, { f: 1900, q: 0.8, v: 0.16, d: 0.2, to: warm });
                    if (s16 % 2 === 0 || Math.random() < 0.25) hit(t, { type: 'highpass', f: 7000, q: 0.5, v: s16 % 4 === 2 ? 0.04 : 0.022, d: 0.045, p: 0.2, to: warm });
                    if (s16 % 4 === 2 && Math.random() < 0.35) keys(t, ch[Math.floor(Math.random() * 4)] + 12);
                    if (Math.random() < 0.08) hit(t, { f: 2500 + Math.random() * 3000, q: 1, v: 0.03 + Math.random() * 0.05, d: 0.006, p: Math.random() - 0.5 });
                    next += beat / 4; step++;
                }
            };
            run(); every(run, 60);
        },
        cafe() {
            const c = SND.ctx, b = SND.bus;
            const room = noise('brown'); chain(room, filt('lowpass', 380), gain(0.45), b); room.start(); SND.src.push(room);
            // people talking softly: noise through moving formants, in bursts of syllables
            for (let v = 0; v < 4; v++) {
                const src = noise('pink'), f1 = filt('bandpass', 500, 4), f2 = filt('bandpass', 1300, 5), g = gain(0), m = gain(1); src.connect(f1); src.connect(f2); f1.connect(g); f2.connect(gain(0.5)).connect(g); chain(g, pan(v / 1.5 - 1), m, b); src.start(); SND.src.push(src);
                const lvl = 0.12 + Math.random() * 0.1, talk = () => {
                    let t = c.currentTime + 0.05; const n = 6 + Math.floor(Math.random() * 18);
                    for (let i = 0; i < n; i++) { const d = 0.1 + Math.random() * 0.16; g.gain.setTargetAtTime(lvl * (0.4 + Math.random() * 0.6), t, 0.03); g.gain.setTargetAtTime(lvl * 0.08, t + d * 0.7, 0.03); f1.frequency.setTargetAtTime(350 + Math.random() * 500, t, 0.04); f2.frequency.setTargetAtTime(1000 + Math.random() * 1300, t, 0.04); t += d; }
                    g.gain.setTargetAtTime(0, t, 0.1); later(talk, (t - c.currentTime) * 1000 + 400 + Math.random() * 2600);
                };
                later(talk, Math.random() * 1500);
            }
            const clink = () => { const t = c.currentTime + 0.02, f = 2100 + Math.random() * 900, p = Math.random() * 1.6 - 0.8; hit(t, { tones: [[f, 1], [f * 1.51, 0.6], [f * 2.32, 0.35]], v: 0.04 + Math.random() * 0.05, d: 0.35 + Math.random() * 0.3, p }); if (Math.random() < 0.4) hit(t + 0.12, { tones: [[f * 1.05, 1], [f * 1.6, 0.5]], v: 0.03, d: 0.3, p }); later(clink, 1800 + Math.random() * 5000); };
            later(clink, 900);
            const steam = () => { const t = c.currentTime + 0.05, s = noise('white', 2), g = c.createGain(); g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.05, t + 0.8); g.gain.exponentialRampToValueAtTime(0.0001, t + 3.2); chain(s, filt('highpass', 2500), g, pan(-0.6), b); s.start(t); s.stop(t + 3.3); later(steam, 25000 + Math.random() * 30000); };
            later(steam, 9000);
        },
    };
    function sndStop(now) {
        SND.tm.forEach((t) => { clearTimeout(t); clearInterval(t); }); SND.tm = [];
        const bus = SND.bus, src = SND.src || []; SND.bus = null; SND.src = []; SND.cur = 'off';
        if (!bus || !SND.ctx) return; const t = SND.ctx.currentTime, end = now ? 0.05 : 0.8;
        bus.gain.cancelScheduledValues(t); bus.gain.setValueAtTime(bus.gain.value, t); bus.gain.linearRampToValueAtTime(0, t + end);
        setTimeout(() => { src.forEach((n) => { try { n.stop(); } catch (e) {} }); try { bus.disconnect(); } catch (e) {} }, end * 1000 + 100);
    }
    function sndPlay(kind) {
        sndStop(); if (!BUILD[kind] || !sndCtx()) return;
        SND.cur = kind; SND.src = []; SND.bus = gain(0); SND.bus.connect(SND.out);
        const t = SND.ctx.currentTime; SND.bus.gain.setValueAtTime(0, t); SND.bus.gain.linearRampToValueAtTime(1, t + 1.5);
        try { BUILD[kind](); } catch (e) { console.warn(e); }
    }
    function sndThunder() {
        if (SND.cur !== 'rain' || !SND.ctx) return; const c = SND.ctx, t = c.currentTime + 0.5 + Math.random() * 1.2, s = noise('brown'), g = c.createGain();
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(1.1, t + 0.25); g.gain.setTargetAtTime(0.5, t + 0.4, 0.3); g.gain.exponentialRampToValueAtTime(0.0001, t + 4.5);
        chain(s, filt('lowpass', 170), g, SND.bus); s.start(t); s.stop(t + 4.6);
    }
    document.addEventListener('visibilitychange', () => { if (!SND.ctx) return; if (document.hidden) SND.ctx.suspend().catch(() => {}); else if (SND.cur !== 'off') SND.ctx.resume().catch(() => {}); });

    Object.assign(app, {
        _gtBase() { return this._isNative() ? 'https://efcegxsax-glitch.github.io/Shop-Iraq-/' : ''; },
        _gtChar() { try { const c = localStorage.getItem(CHAR_KEY); if (CH.some((x) => x[0] === c)) return c; } catch (e) {} return CH[0][0]; },
        _gtName() { return String((this.currentUser && this.currentUser.fullName) || 'طالب').slice(0, 60); },
        _gtPics(sel) {
            return `<div class="gt-chars">${CH.map(([id, n]) => `<button type="button" class="gt-ch${id === sel ? ' on' : ''}" data-c="${id}" onclick="app.gtPick(this.dataset.c)"><img src="${this._gtBase()}g3d/p/${id}.jpg" alt="" loading="lazy"><span>${n}</span></button>`).join('')}</div>`;
        },
        _gtSub() { const v = ls(SUB_KEY); return SUB[v] ? v : ''; },
        _gtSubs(sel) {
            return `<div class="gt-subs">${[['', 'بدون', '#94a3b8'], ...Object.keys(SUB).map((k) => [k, SUB[k][0], SUB[k][1]])].map(([k, n, c]) => `<button type="button" class="gt-sb${k === sel ? ' on' : ''}" data-s="${k}" style="--c:${c}" onclick="app.gtPickSub(this.dataset.s)"><i></i>${n}</button>`).join('')}</div>`;
        },
        gtPickSub(k) {
            if (k && !SUB[k]) return; ls(SUB_KEY, k); document.querySelectorAll('.gt-sb').forEach((b) => b.classList.toggle('on', b.dataset.s === k));
            if (ST && ST.mref) { H().update(ST.mref, { sub: k || null }).catch(() => {}); if (ST.members[this.authUid]) ST.members[this.authUid].sub = k || undefined; this._gtSeats(); this._gtCloseSheet(); }
        },
        _gtThemes(sel, fn) {
            return `<div class="gt-ths">${Object.keys(TH).map((k) => `<button type="button" class="gt-th${k === sel ? ' on' : ''}" data-t="${k}" style="background:${TH[k][2]}" onclick="app.${fn}(this.dataset.t)"><span>${TH[k][1]}</span><b>${TH[k][0]}</b></button>`).join('')}</div>`;
        },
        gtPickTh(k) { if (!TH[k]) return; this._gtNewTh = k; document.querySelectorAll('.gt-th').forEach((b) => b.classList.toggle('on', b.dataset.t === k)); },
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
            this._gtNewTh = 'sunset';
            this._gtSheet(`<h3>تجمع جديد</h3><p class="gt-s">اختار اسم وجو الغرفة وشخصيتك، وتاخذ رقم ورمز تشاركهم</p>
                <label class="gt-l">اسم التجمع</label><input id="gtNm" class="gt-in" maxlength="40" placeholder="مثلاً: شلة الفيزياء" value="">
                <label class="gt-l">جو الغرفة</label>${this._gtThemes('sunset', 'gtPickTh')}
                <label class="gt-l">شخصيتك</label>${this._gtPics(this._gtChar())}
                <label class="gt-l">شنو تدرس؟</label>${this._gtSubs(this._gtSub())}
                <button class="gt-btn" id="gtGo" onclick="app.gtCreate()"><i data-lucide="sparkles"></i>سوّي التجمع</button>`);
        },
        _gtMe(k) { const o = { n: this._gtName(), c: this._gtChar(), s: 0, at: 0, k }, sub = this._gtSub(); if (sub) o.sub = sub; return o; },
        async gtCreate() {
            const n = String((document.getElementById('gtNm') || {}).value || '').trim().slice(0, 40) || 'تجمع ' + this._gtName().split(' ')[0];
            const b = document.getElementById('gtGo'); if (b) { b.disabled = true; b.textContent = 'جاي يسوي...'; }
            const uid = this.authUid, k = digits(6), now = Date.now();
            for (let tries = 0; tries < 5; tries++) {
                const id = String(100000 + Math.floor(Math.random() * 900000));
                try {
                    await H().update(H().ref(window.firebaseDb), {
                        ['gatherKey/' + id]: k,
                        ['gather/' + id + '/meta']: { n, o: uid, at: now, th: TH[this._gtNewTh] ? this._gtNewTh : 'sunset' },
                        ['gather/' + id + '/m/' + uid]: this._gtMe(k),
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
                <label class="gt-l">شنو تدرس؟</label>${this._gtSubs(this._gtSub())}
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
                await H().set(R('gather/' + id + '/m/' + uid), this._gtMe(k));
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
                    <div class="gt-side">
                        <button onclick="app.gtTimerSheet()" aria-label="المؤقت"><i data-lucide="timer"></i><small>المؤقت</small></button>
                        <button onclick="app.gtSubSheet()" aria-label="مادتي"><i data-lucide="book-open"></i><small>مادتي</small></button>
                        <button onclick="app.gtSndSheet()" aria-label="الأصوات" id="gtSndB" class="${this._gtSnd() !== 'off' ? 'on' : ''}"><i data-lucide="${SNDS[this._gtSnd()][1]}"></i><small>الصوت</small></button>
                        <button onclick="app.gtThSheet()" aria-label="جو الغرفة" id="gtThB" hidden><i data-lucide="palette"></i><small>الجو</small></button>
                    </div>
                    <div class="gt-bot">
                        <div class="gt-rx">${Object.keys(RX).map((k) => `<button onclick="app.gtReact('${k}')" aria-label="${k}">${RX[k]}</button>`).join('')}</div>
                        <div class="gt-bar">
                            <input id="gtMsg" class="gt-msg" maxlength="300" placeholder="اكتب لأصدقائك..." onkeydown="if(event.key==='Enter')app.gtSend()">
                            <button class="gt-ib send" onclick="app.gtSend()" aria-label="إرسال"><i data-lucide="send"></i></button></div>
                    </div>
                </div>`;
            document.body.appendChild(el); document.body.classList.add('gt-on'); lucide.createIcons();
            ST = { id, el, members: {}, un: [], meta: meta.val(), k: mine.val().k || '', tm: null, bubbles: {}, rx: [], seen: {}, study: 0 };
            let mod; try { mod = await loadMod(); } catch (e) { this.showToast('ما انحمل التجمع، تأكد من النت'); this._gtLeave(true); return; }
            if (!ST || ST.id !== id) return;
            ST.mod = mod; if (!this._gtBuild()) return;
            this._gtThBtn(); this._gtSndOn();
            const { onValue, onChildAdded, query, limitToLast, onDisconnect, update, serverTimestamp } = H();
            // members: who is here, where they sit
            ST.un.push(onValue(R('gather/' + id + '/m'), (s) => {
                if (!ST) return; ST.members = s.val() || {};
                if (!ST.members[uid]) { this.showToast('انشالت عضويتك من التجمع'); this._gtLeave(true); this.gtOpen(); return; }
                this._gtSeats();
            }, () => { if (ST) { this.showToast('انقطع التجمع'); this._gtLeave(true); this.gtOpen(); } }));
            ST.un.push(onValue(R('gather/' + id + '/meta'), (s) => { if (!ST) return; if (!s.exists()) { this.showToast('صاحب التجمع مسحه'); this._gtLeave(true); this.gtOpen(); return; } ST.meta = s.val(); const t = document.getElementById('gtTitle'); if (t) t.textContent = ST.meta.n; this._gtThBtn(); if (ST.room && ST.room.th !== this._gtTh()) this._gtBuild(); }));
            ST.un.push(onValue(R('gather/' + id + '/tm'), (s) => { if (ST) { ST.tm = s.val(); this._gtClock(); } }));
            ST.un.push(onChildAdded(query(R('gather/' + id + '/ch'), limitToLast(1)), (s) => { const v = s.val(); if (!ST || !v || ST.seen[s.key]) return; ST.seen[s.key] = 1; if (Date.now() - (v.at || 0) < 60000) this._gtBubble(v.u, v.t); }));
            ST.un.push(onChildAdded(query(R('gather/' + id + '/rx'), limitToLast(6)), (s) => { const v = s.val(); if (!ST || !v || Date.now() - (v.at || 0) > 15000) return; this._gtFloat(v.u, v.e); if (ST.room) ST.room.glance(v.u); }));
            // I am here: my seat and a heartbeat; gone (at = 0) when the connection drops
            const mref = R('gather/' + id + '/m/' + uid); ST.mref = mref;
            const beat = () => { if (!ST) return; update(mref, { at: serverTimestamp(), n: this._gtName(), c: this._gtChar(), s: this._gtMySeat(), st: 's', sub: this._gtSub() || null }).catch(() => {}); };
            try { onDisconnect(mref).update({ at: 0 }); } catch (e) {}
            beat(); ST.hb = setInterval(beat, HEART);
            ST.tick = setInterval(() => { this._gtClock(); this._gtSeats(); this._gtStudyTick(); }, 1000);
            H().set(R('gatherMine/' + uid + '/' + id), { n: String(ST.meta.n || 'تجمع').slice(0, 40), at: Date.now() }).catch(() => {});
        },
        _gtTh() { return ST && ST.meta && TH[ST.meta.th] ? ST.meta.th : 'sunset'; },
        _gtBuild() {
            if (!ST || !ST.mod) return false;
            if (ST.room) { ST.room.dispose(); ST.room = null; }
            const l = document.getElementById('gtLoad'); if (l) l.classList.remove('off');
            let room; try { room = new ST.mod.Gather3D(document.getElementById('gt3d'), { base: this._gtBase(), th: this._gtTh() }); } catch (e) { console.warn(e); this.showToast('ما كدرت أشغل العرض ثلاثي الأبعاد'); this._gtLeave(true); return false; }
            ST.room = room; room.onFrame = () => this._gtTags(); room.onBolt = () => this._gtThunder();
            room.start(() => !!ST && this.currentView === 'gatherView');
            room.ready.then(() => { const el = document.getElementById('gtLoad'); if (el && ST && ST.room === room) el.classList.add('off'); });
            this._gtSeats(); this._gtClock();
            return true;
        },
        _gtOwner() { return !!(ST && ST.meta && ST.meta.o === this.authUid); },
        _gtThBtn() { const b = document.getElementById('gtThB'); if (b) b.hidden = !this._gtOwner(); },
        gtThSheet() {
            if (!this._gtOwner()) return;
            this._gtSheet(`<h3>جو الغرفة</h3><p class="gt-s">يتغير عند كل اللي داخل التجمع</p>${this._gtThemes(this._gtTh(), 'gtSetTh')}`);
        },
        gtSetTh(k) {
            this._gtCloseSheet(); if (!ST || !TH[k] || !this._gtOwner() || k === this._gtTh()) return;
            H().set(R('gather/' + ST.id + '/meta/th'), k).then(() => H().set(R('gather/' + ST.id + '/ch/' + newKey()), { u: this.authUid, n: this._gtName(), t: `${TH[k][1]} غيّرت جو الغرفة: ${TH[k][0]}`, at: Date.now() })).catch(() => this.showToast('ما صار، حاول مرة ثانية'));
        },
        _gtSnd() { const v = ls(SND_KEY); return SNDS[v] ? v : 'off'; },
        _gtVol() { const v = parseFloat(ls(VOL_KEY)); return v >= 0 && v <= 1 ? v : 0.6; },
        // start my sound when I walk in (the phone may want a tap first)
        _gtSndOn() {
            const k = this._gtSnd(); SND.vol = this._gtVol(); if (SND.out) SND.out.gain.value = SND.vol; if (k === 'off') return; sndPlay(k);
            if (SND.ctx && SND.ctx.state !== 'running' && ST) { const go = () => { if (SND.ctx) SND.ctx.resume().catch(() => {}); }; ST.el.addEventListener('pointerdown', go, { once: true }); }
        },
        _gtThunder() { sndThunder(); },
        gtSndSheet() {
            const cur = SND.cur !== 'off' ? SND.cur : 'off';
            this._gtSheet(`<h3>أصوات هادئة</h3><p class="gt-s">تشتغل عندك بس، أصدقائك ما يسمعوها</p>
                <div class="gt-snds">${Object.keys(SNDS).map((k) => `<button type="button" class="gt-sn${k === cur ? ' on' : ''}" data-k="${k}" onclick="app.gtSnd(this.dataset.k)"><i data-lucide="${SNDS[k][1]}"></i><b>${SNDS[k][0]}</b></button>`).join('')}</div>
                <label class="gt-l">مستوى الصوت</label><input type="range" class="gt-vol" min="0" max="100" value="${Math.round(this._gtVol() * 100)}" oninput="app.gtVol(this.value)">`);
        },
        gtSnd(k) {
            if (!SNDS[k]) return; ls(SND_KEY, k); SND.vol = this._gtVol();
            if (k === 'off') sndStop(); else sndPlay(k);
            document.querySelectorAll('.gt-sn').forEach((b) => b.classList.toggle('on', b.dataset.k === k));
            const b = document.getElementById('gtSndB'); if (b) { b.classList.toggle('on', k !== 'off'); b.querySelector('svg, i').outerHTML = `<i data-lucide="${SNDS[k][1]}"></i>`; lucide.createIcons(); }
        },
        gtVol(v) { const x = Math.max(0, Math.min(1, v / 100)); ls(VOL_KEY, String(x)); SND.vol = x; if (SND.out) SND.out.gain.setTargetAtTime(x, SND.ctx.currentTime, 0.05); },
        gtSubSheet() { this._gtSheet(`<h3>شنو تدرس هسه؟</h3><p class="gt-s">يتلوّن كتابك بلون المادة، وتطلع تحت اسمك</p>${this._gtSubs(this._gtSub())}`); },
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
                used.add(s); list.push({ uid: u, name: m.n || 'طالب', char: u === this.authUid ? this._gtChar() : m.c, seat: s, me: u === this.authUid, mins: m.mins || 0, sub: u === this.authUid ? this._gtSub() : (SUB[m.sub] ? m.sub : '') });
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
                const sb = SUB[t.m.sub];
                html += `<span class="gt-tag${t.m.me ? ' me' : ''}" style="transform:translate(${t.x.toFixed(1)}px,${t.y.toFixed(1)}px) translate(-50%,-100%)">${esc(t.m.name.split(' ')[0])}${t.loading ? ' <i>…</i>' : ''}${sb ? `<small style="--c:${sb[1]}">${sb[0]}</small>` : ''}</span>`;
                const b = ST.bubbles[t.uid], up = sb ? 42 : 26; if (b && now - b.at < 6500) html += `<span class="gt-bub" style="transform:translate(${t.x.toFixed(1)}px,${(t.y - up).toFixed(1)}px) translate(-50%,-100%)">${esc(b.t)}</span>`;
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
            const s = ST; if (!s) return; this._gtPay(); ST = null; sndStop(true);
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
