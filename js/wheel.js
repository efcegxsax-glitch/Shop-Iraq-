// عجلة الحظ: one spin a day after studying an hour (the panel sets the minutes). The prize is drawn by the Worker ("spin"), which
// checks the day's study (rw/{uid}.dm) and writes wheelSpin/{uid}/{day}; this page only shows the wheel turning to that prize, then
// claims its points under the database rules. A phone-credit prize asks for the network and the number.
// The wheel is drawn on a canvas: a gold rim with bulbs, a glossy face with metal pegs, and a flapper that the pegs kick, with a
// click (and a tiny buzz) at every peg. Loaded on demand by app._need('wheel').
(function () {
    // older phones' canvas lacks roundRect (used by the drawings): a plain version
    if (window.CanvasRenderingContext2D && !CanvasRenderingContext2D.prototype.roundRect) {
        CanvasRenderingContext2D.prototype.roundRect = function (x, y, w, h, r) {
            const a = [].concat(r == null ? 0 : r), tl = +a[0] || 0, tr = +(a[1] ?? a[0]) || 0, br = +(a[2] ?? a[0]) || 0, bl = +(a[3] ?? a[1] ?? a[0]) || 0;
            this.moveTo(x + tl, y); this.lineTo(x + w - tr, y); this.arcTo(x + w, y, x + w, y + tr, tr); this.lineTo(x + w, y + h - br); this.arcTo(x + w, y + h, x + w - br, y + h, br);
            this.lineTo(x + bl, y + h); this.arcTo(x, y + h, x, y + h - bl, bl); this.lineTo(x, y + tl); this.arcTo(x, y, x + tl, y, tl); return this;
        };
    }
    const TAU = Math.PI * 2;
    const SEG = ['10', '100', '10', '1000', '10', '100', '10', 'card'];
    const LAB = { 10: '10', 100: '100', 1000: '1000', card: 'رصيد' };
    const SUB = { 10: 'نقاط', 100: 'نقطة', 1000: 'نقطة', card: 'زين · آسيا' };
    const COL = [['#9F1239', '#E11D48'], ['#1E3A8A', '#2563EB'], ['#065F46', '#059669'], ['#92400E', '#F59E0B'], ['#9F1239', '#E11D48'], ['#1E3A8A', '#2563EB'], ['#065F46', '#059669'], ['#4C1D95', '#7C3AED']];
    const S = TAU / SEG.length;

    // ---------- sound: a peg click and a win chime, made on the fly (no files) ----------
    let AC = null;
    const ac = () => { try { AC = AC || new (window.AudioContext || window.webkitAudioContext)(); if (AC.state === 'suspended') AC.resume(); } catch (e) { AC = null; } return AC; };
    function click(v) {
        const a = AC; if (!a) return;
        const n = Math.floor(a.sampleRate * 0.018), buf = a.createBuffer(1, n, a.sampleRate), d = buf.getChannelData(0);
        for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / n, 6);
        const src = a.createBufferSource(), bp = a.createBiquadFilter(), g = a.createGain();
        src.buffer = buf; bp.type = 'bandpass'; bp.frequency.value = 2400; bp.Q.value = 1.4; g.gain.value = 0.55 * v;
        src.connect(bp); bp.connect(g); g.connect(a.destination); src.start();
    }
    function chime(big) {
        const a = AC; if (!a) return;
        const notes = big ? [523, 659, 784, 1047, 1319] : [659, 880, 1175];
        notes.forEach((f, i) => {
            const o = a.createOscillator(), g = a.createGain(), t = a.currentTime + i * 0.11;
            o.type = 'triangle'; o.frequency.value = f; g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(0.18, t + 0.02); g.gain.exponentialRampToValueAtTime(0.001, t + 0.6);
            o.connect(g); g.connect(a.destination); o.start(t); o.stop(t + 0.65);
        });
    }

    // ---------- the wheel face, drawn once (it only turns) ----------
    function face(R, dpr) {
        const c = document.createElement('canvas'), D = Math.ceil(R * 2 * dpr);
        c.width = c.height = D;
        const g = c.getContext('2d'); g.scale(dpr, dpr); g.translate(R, R);
        for (let i = 0; i < SEG.length; i++) {
            const a0 = -Math.PI / 2 + i * S, a1 = a0 + S, [dk, lt] = COL[i];
            const gr = g.createRadialGradient(0, 0, R * 0.12, 0, 0, R);
            gr.addColorStop(0, lt); gr.addColorStop(0.55, lt); gr.addColorStop(1, dk);
            g.fillStyle = gr; g.beginPath(); g.moveTo(0, 0); g.arc(0, 0, R, a0, a1); g.closePath(); g.fill();
            // a soft light band along each wedge, as on a lacquered wheel
            const sh = g.createLinearGradient(Math.cos(a0) * R, Math.sin(a0) * R, Math.cos(a1) * R, Math.sin(a1) * R);
            sh.addColorStop(0, 'rgba(255,255,255,.10)'); sh.addColorStop(0.5, 'rgba(255,255,255,0)'); sh.addColorStop(1, 'rgba(0,0,0,.18)');
            g.fillStyle = sh; g.beginPath(); g.moveTo(0, 0); g.arc(0, 0, R, a0, a1); g.closePath(); g.fill();
        }
        // gold separators
        for (let i = 0; i < SEG.length; i++) {
            const a = -Math.PI / 2 + i * S;
            g.strokeStyle = '#7C5A12'; g.lineWidth = 4; g.beginPath(); g.moveTo(Math.cos(a) * R * 0.2, Math.sin(a) * R * 0.2); g.lineTo(Math.cos(a) * R, Math.sin(a) * R); g.stroke();
            g.strokeStyle = '#FDE68A'; g.lineWidth = 1.6; g.beginPath(); g.moveTo(Math.cos(a) * R * 0.2, Math.sin(a) * R * 0.2); g.lineTo(Math.cos(a) * R, Math.sin(a) * R); g.stroke();
        }
        // the labels, along the radius
        for (let i = 0; i < SEG.length; i++) {
            const k = SEG[i], a = -Math.PI / 2 + (i + 0.5) * S;
            g.save(); g.rotate(a); g.translate(R * 0.64, 0); g.rotate(Math.PI / 2);
            g.textAlign = 'center'; g.textBaseline = 'middle';
            const big = k === '1000' || k === 'card';
            g.font = `900 ${Math.round(R * (k === 'card' ? 0.15 : k === '1000' ? 0.15 : 0.17))}px system-ui, -apple-system, Tahoma, sans-serif`;
            g.lineWidth = Math.max(3, R * 0.025); g.strokeStyle = 'rgba(0,0,0,.45)'; g.strokeText(LAB[k], 0, 0);
            g.fillStyle = big ? '#FEF3C7' : '#fff'; g.shadowColor = big ? 'rgba(253,230,138,.9)' : 'rgba(0,0,0,.4)'; g.shadowBlur = big ? 10 : 2; g.fillText(LAB[k], 0, 0); g.shadowBlur = 0;
            g.font = `700 ${Math.round(R * 0.068)}px system-ui, -apple-system, Tahoma, sans-serif`; g.fillStyle = 'rgba(255,255,255,.85)'; g.fillText(SUB[k], 0, R * 0.14);
            if (k === 'card') { g.strokeStyle = '#FEF3C7'; g.lineWidth = 2; g.beginPath(); g.roundRect(-R * 0.045, -R * 0.29, R * 0.09, R * 0.14, 3); g.stroke(); }
            g.restore();
        }
        // the inner ring and the metal pegs at the edge
        g.strokeStyle = 'rgba(0,0,0,.35)'; g.lineWidth = R * 0.03; g.beginPath(); g.arc(0, 0, R * 0.985, 0, TAU); g.stroke();
        for (let i = 0; i < SEG.length * 2; i++) {
            const a = -Math.PI / 2 + i * S / 2, x = Math.cos(a) * R * 0.92, y = Math.sin(a) * R * 0.92, r = i % 2 ? R * 0.018 : R * 0.03;
            const pg = g.createRadialGradient(x - r * 0.4, y - r * 0.4, r * 0.1, x, y, r);
            pg.addColorStop(0, '#FFFFFF'); pg.addColorStop(0.4, '#E5E7EB'); pg.addColorStop(1, '#6B7280');
            g.fillStyle = pg; g.beginPath(); g.arc(x, y, r, 0, TAU); g.fill();
        }
        return c;
    }

    Object.assign(app, {
        wheelOpen() {
            const box = document.getElementById('wheelContent');
            if (!box) return;
            this._wh = this._wh || {};
            const w = this._wh;
            box.innerHTML = `<div class="wh">
                <div class="wh-stage" id="whStage"><canvas id="whCv"></canvas><canvas id="whFx" class="wh-fx"></canvas></div>
                <div class="wh-prog"><div><span id="whTxt">...</span><b id="whMin"></b></div><i><em id="whBar"></em></i></div>
                <button class="wh-go" id="whGo" disabled onclick="app.wheelSpin()">...</button>
                <div class="wh-odds"><span><i style="background:#E11D48"></i>10</span><span><i style="background:#2563EB"></i>100</span><span><i style="background:#F59E0B"></i>1000</span><span><i style="background:#7C3AED"></i>رصيد</span></div>
                <div id="whOut"></div>
                <p class="wh-note">لفة وحدة كل يوم بعد ما تدرس بالتطبيق. النقاط تنضاف لحسابك مباشرة.</p>
            </div>`;
            this._whDraw();
            this._whListen();
            this._whUi();
        },
        _whClose() { const w = this._wh; if (!w) return; w.alive = false; cancelAnimationFrame(w.raf); (w.off || []).forEach((f) => f()); w.off = null; },
        _whDay() { const t = Date.now() + (this._srvOff || 0) + 3 * 3600000, d = new Date(t); return { n: Math.floor(t / 86400000), s: d.toISOString().slice(0, 10) }; },
        _whListen() {
            const w = this._wh;
            (w.off || []).forEach((f) => f()); w.off = [];
            if (!window.firebaseDb) return;
            const { ref, onValue } = window.firebaseDbHelpers, day = this._whDay();
            w.day = day;
            w.off.push(onValue(ref(window.firebaseDb, 'wheel/cfg'), (s) => { w.cfg = s.val() || {}; this._whUi(); }, () => {}));
            if (!this.isLoggedIn || !this.authUid) { this._whUi(); return; }
            const uid = this.authUid;
            w.off.push(onValue(ref(window.firebaseDb, 'rw/' + uid), (s) => { const v = s.val() || {}; w.mins = Number(v.d) === day.n ? Number(v.dm) || 0 : 0; this._whUi(); }, () => {}));
            w.off.push(onValue(ref(window.firebaseDb, 'wheelSpin/' + uid + '/' + day.s), (s) => { w.spin = s.val(); this._whUi(); if (w.spin && !w.busy) this._whSettle(); }, () => {}));
        },
        // the button and the progress line
        _whUi() {
            const w = this._wh || {}, need = Number((w.cfg || {}).min) || 60, mins = Math.min(need, w.mins || 0), btn = document.getElementById('whGo');
            if (!btn) return;
            const txt = document.getElementById('whTxt'), mn = document.getElementById('whMin'), bar = document.getElementById('whBar');
            if (bar) bar.style.width = Math.round(mins / need * 100) + '%';
            if (mn) mn.textContent = mins + ' / ' + need + ' د';
            if (!this.isLoggedIn) { btn.disabled = false; btn.textContent = 'سجّل دخول حتى تلف'; btn.onclick = () => this.goToAuth('login'); if (txt) txt.textContent = 'دراسة اليوم'; return; }
            btn.onclick = () => this.wheelSpin();
            if ((w.cfg || {}).on === false) { btn.disabled = true; btn.textContent = 'العجلة متوقفة هسه'; return; }
            if (w.busy) { btn.disabled = true; btn.textContent = 'تدور...'; return; }
            if (w.spin) { btn.disabled = true; btn.textContent = 'لفيت اليوم · ترجع باچر'; if (txt) txt.textContent = 'خلصت دراسة اليوم'; return; }
            if (mins < need) { btn.disabled = true; btn.textContent = 'باقيلك ' + (need - mins) + ' دقيقة دراسة'; if (txt) txt.textContent = 'ادرس وتنفتح لفة اليوم'; return; }
            btn.disabled = false; btn.textContent = 'لفّ العجلة'; if (txt) txt.textContent = 'لفة اليوم جاهزة!';
        },

        // ---------- drawing ----------
        _whDraw() {
            const w = this._wh, cv = document.getElementById('whCv'), fx = document.getElementById('whFx'), st = document.getElementById('whStage');
            if (!cv || !st) return;
            const dpr = Math.min(2, window.devicePixelRatio || 1), Wd = Math.min(st.clientWidth, 400), H = Wd;
            [cv, fx].forEach((c) => { c.width = Wd * dpr; c.height = H * dpr; c.style.width = Wd + 'px'; c.style.height = H + 'px'; });
            const g = cv.getContext('2d'), gf = fx.getContext('2d'); g.scale(dpr, dpr); gf.scale(dpr, dpr);
            const cx = Wd / 2, cy = H / 2 + 6, Rr = Wd * 0.43, R = Rr * 0.86;
            const img = face(R, dpr);
            w.th = w.th || 0; w.v = 0; w.flap = 0; w.fv = 0; w.alive = true; w.peg = Math.floor(w.th / (S / 2)); w.conf = [];
            let last = performance.now(), lastClick = 0;
            const frame = (now) => {
                if (!w.alive) return;
                const dt = Math.min(0.05, (now - last) / 1000); last = now;
                // motion: wind up, coast until the answer, then slow down onto the prize
                if (w.mode === 'wind') { w.v = Math.min(14, w.v + 28 * dt); w.th += w.v * dt; if (w.ans && w.v >= 14) this._whAim(); }
                else if (w.mode === 'stop') {
                    const u = Math.min(1, (now - w.t0) / (w.T * 1000)), e = 1 - Math.pow(1 - u, 3), prev = w.th;
                    w.th = w.th0 + w.D * e; w.v = (w.th - prev) / Math.max(dt, 0.001);
                    if (u >= 1) { w.mode = ''; w.v = 0; this._whLanded(); }
                }
                // the pegs kick the flapper; each kick clicks
                const pg = Math.floor(w.th / (S / 2));
                if (pg !== w.peg) { w.peg = pg; w.fv -= Math.min(22, 4 + Math.abs(w.v) * 1.6); if (now - lastClick > 28) { click(Math.min(1, 0.35 + Math.abs(w.v) / 14)); lastClick = now; try { if (navigator.vibrate && Math.abs(w.v) < 9) navigator.vibrate(4); } catch (e) {} } }
                w.fv += (-140 * w.flap - 10 * w.fv) * dt; w.flap += w.fv * dt; w.flap = Math.max(-0.75, Math.min(0.2, w.flap));
                // stage
                g.clearRect(0, 0, Wd, H);
                const bg = g.createRadialGradient(cx, cy - Rr * 0.4, Rr * 0.2, cx, cy, Wd * 0.8); bg.addColorStop(0, '#3B1D6E'); bg.addColorStop(0.55, '#1A0F35'); bg.addColorStop(1, '#07040F');
                g.fillStyle = bg; g.fillRect(0, 0, Wd, H);
                g.save(); g.globalAlpha = 0.07; g.fillStyle = '#fff'; g.beginPath(); g.moveTo(cx - 30, 0); g.lineTo(cx + 30, 0); g.lineTo(cx + Rr * 1.2, H); g.lineTo(cx - Rr * 1.2, H); g.fill(); g.restore();
                // shadow under the wheel
                g.save(); g.fillStyle = 'rgba(0,0,0,.55)'; g.filter = 'blur(10px)'; g.beginPath(); g.ellipse(cx, cy + Rr * 0.08, Rr * 1.02, Rr * 1.0, 0, 0, TAU); g.fill(); g.restore();
                // the gold rim: a ring with a bevel
                const rim = g.createLinearGradient(cx - Rr, cy - Rr, cx + Rr, cy + Rr);
                rim.addColorStop(0, '#FFF1B8'); rim.addColorStop(0.25, '#E5B53A'); rim.addColorStop(0.5, '#8A5A0B'); rim.addColorStop(0.75, '#E9C25B'); rim.addColorStop(1, '#7A4E08');
                g.fillStyle = rim; g.beginPath(); g.arc(cx, cy, Rr, 0, TAU); g.fill();
                const rim2 = g.createLinearGradient(cx, cy - Rr, cx, cy + Rr); rim2.addColorStop(0, '#6B4508'); rim2.addColorStop(1, '#F7D774');
                g.fillStyle = rim2; g.beginPath(); g.arc(cx, cy, R * 1.035, 0, TAU); g.fill();
                // bulbs
                const n = 24, mode = w.win ? 'win' : w.mode ? 'run' : 'idle', tt = now / 1000;
                for (let i = 0; i < n; i++) {
                    const a = i / n * TAU, x = cx + Math.cos(a) * Rr * 0.935, y = cy + Math.sin(a) * Rr * 0.935;
                    const on = mode === 'win' ? Math.floor(tt * 6) % 2 === 0 : mode === 'run' ? (i + Math.floor(tt * 14)) % 3 === 0 : (i + Math.floor(tt * 2.5)) % 2 === 0;
                    g.fillStyle = on ? '#FFFBEB' : '#78350F';
                    if (on) { g.shadowColor = '#FDE68A'; g.shadowBlur = 12; }
                    g.beginPath(); g.arc(x, y, Rr * 0.03, 0, TAU); g.fill(); g.shadowBlur = 0;
                    if (on) { g.fillStyle = 'rgba(255,255,255,.95)'; g.beginPath(); g.arc(x - Rr * 0.008, y - Rr * 0.01, Rr * 0.011, 0, TAU); g.fill(); }
                }
                // the turning face
                g.save(); g.translate(cx, cy); g.rotate(w.th); g.drawImage(img, -R, -R, R * 2, R * 2); g.restore();
                // the winning wedge glows
                if (w.win != null) { g.save(); g.translate(cx, cy); g.rotate(w.th); const a0 = -Math.PI / 2 + w.win * S; g.globalAlpha = 0.25 + 0.2 * Math.sin(tt * 8); g.fillStyle = '#FFFBEB'; g.beginPath(); g.moveTo(0, 0); g.arc(0, 0, R, a0, a0 + S); g.closePath(); g.fill(); g.restore(); }
                // gloss: a soft reflection that stays still while the face turns
                const gl = g.createLinearGradient(cx, cy - R, cx, cy + R * 0.2); gl.addColorStop(0, 'rgba(255,255,255,.22)'); gl.addColorStop(0.6, 'rgba(255,255,255,0)');
                g.fillStyle = gl; g.beginPath(); g.ellipse(cx, cy - R * 0.32, R * 0.82, R * 0.6, 0, Math.PI, 0); g.fill();
                const vg = g.createRadialGradient(cx, cy, R * 0.6, cx, cy, R); vg.addColorStop(0, 'rgba(0,0,0,0)'); vg.addColorStop(1, 'rgba(0,0,0,.28)');
                g.fillStyle = vg; g.beginPath(); g.arc(cx, cy, R, 0, TAU); g.fill();
                // hub
                const hr = R * 0.2, hb = g.createRadialGradient(cx - hr * 0.35, cy - hr * 0.4, hr * 0.1, cx, cy, hr);
                hb.addColorStop(0, '#FFF7D6'); hb.addColorStop(0.45, '#F2C94C'); hb.addColorStop(1, '#8A5A0B');
                g.fillStyle = '#5B3A06'; g.beginPath(); g.arc(cx, cy, hr * 1.12, 0, TAU); g.fill();
                g.fillStyle = hb; g.beginPath(); g.arc(cx, cy, hr, 0, TAU); g.fill();
                g.fillStyle = '#7A4E08'; g.font = `900 ${Math.round(hr * 0.55)}px system-ui, Tahoma, sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('★', cx, cy + 1);
                // the flapper at the top, on its pin
                g.save(); g.translate(cx, cy - Rr * 0.99); g.rotate(w.flap);
                g.shadowColor = 'rgba(0,0,0,.5)'; g.shadowBlur = 6; g.shadowOffsetY = 3;
                const fp = g.createLinearGradient(-Rr * 0.07, 0, Rr * 0.07, 0); fp.addColorStop(0, '#7F1D1D'); fp.addColorStop(0.5, '#EF4444'); fp.addColorStop(1, '#7F1D1D');
                g.fillStyle = fp; g.beginPath(); g.moveTo(-Rr * 0.075, -Rr * 0.02); g.quadraticCurveTo(0, -Rr * 0.09, Rr * 0.075, -Rr * 0.02); g.lineTo(0, Rr * 0.17); g.closePath(); g.fill();
                g.shadowBlur = 0; g.shadowOffsetY = 0;
                const pin = g.createRadialGradient(-2, -2, 1, 0, 0, Rr * 0.03); pin.addColorStop(0, '#fff'); pin.addColorStop(1, '#9CA3AF');
                g.fillStyle = pin; g.beginPath(); g.arc(0, 0, Rr * 0.028, 0, TAU); g.fill();
                g.restore();
                // confetti
                gf.clearRect(0, 0, Wd, H);
                for (let i = w.conf.length - 1; i >= 0; i--) {
                    const p = w.conf[i]; p.vy += 260 * dt; p.x += p.vx * dt; p.y += p.vy * dt; p.r += p.vr * dt; p.l -= dt;
                    if (p.l <= 0 || p.y > H + 20) { w.conf.splice(i, 1); continue; }
                    gf.save(); gf.translate(p.x, p.y); gf.rotate(p.r); gf.fillStyle = p.c; gf.globalAlpha = Math.min(1, p.l); gf.fillRect(-p.s / 2, -p.s / 4, p.s, p.s / 2); gf.restore();
                }
                w.raf = requestAnimationFrame(frame);
            };
            w.raf = requestAnimationFrame(frame);
        },

        // ---------- the spin ----------
        async wheelSpin() {
            const w = this._wh;
            if (!w || w.busy || w.spin || !this.isLoggedIn) return;
            const url = this._tutorUrl && this._tutorUrl(), user = window.firebaseAuth && window.firebaseAuth.currentUser;
            if (!url || !user) { this.showToast('ما نكدر نوصل للسيرفر هسه، جرب بعد شوية'); return; }
            ac();
            w.busy = true; w.win = null; w.ans = null; w.mode = 'wind'; this._whUi();
            try { navigator.vibrate && navigator.vibrate(15); } catch (e) {}
            let res = null;
            try {
                const r = await fetch(url + '/', { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + (await user.getIdToken()) }, body: JSON.stringify({ mode: 'spin' }) });
                res = r.ok ? await r.json() : null;
            } catch (e) { res = null; }
            if (!res || !res.ok) {
                w.ans = { fail: true, why: res && res.why, mins: res && res.mins };
            } else {
                w.ans = res;
            }
            if (w.mode === 'wind' && w.v >= 14) this._whAim();
        },
        // pick where to stop: on the prize's wedge (or, after a failure, anywhere), about four turns from here
        _whAim() {
            const w = this._wh, a = w.ans;
            if (!a || w.mode !== 'wind') return;
            let idx;
            if (a.fail) idx = Math.floor(Math.random() * SEG.length);
            else { const opts = SEG.map((k, i) => (k === a.r ? i : -1)).filter((i) => i >= 0); idx = opts[Math.floor(Math.random() * opts.length)]; }
            const jit = (Math.random() - 0.5) * S * 0.6, want = -((idx + 0.5) * S + jit);
            let delta = ((want - w.th) % TAU + TAU) % TAU;
            const k = Math.max(2, Math.round((w.v * 5.2 / 3 - delta) / TAU));
            w.D = delta + k * TAU; w.T = 3 * w.D / w.v; w.th0 = w.th; w.t0 = performance.now(); w.mode = 'stop'; w.target = idx;
        },
        _whLanded() {
            const w = this._wh, a = w.ans;
            w.busy = false;
            if (!a || a.fail) {
                this._whUi();
                this.showToast(a && a.why === 'study' ? 'لازم تدرس ' + ((w.cfg || {}).min || 60) + ' دقيقة اليوم أول' : a && a.why === 'off' ? 'العجلة متوقفة هسه' : 'صار خلل بالاتصال، لفتك باقية. جرب مرة ثانية');
                return;
            }
            w.win = w.target;
            const big = a.r === '1000' || a.r === 'card';
            chime(big);
            try { navigator.vibrate && navigator.vibrate(big ? [60, 40, 60, 40, 120] : [40, 30, 40]); } catch (e) {}
            const st = document.getElementById('whStage'), Wd = st ? st.clientWidth : 360, cols = ['#F59E0B', '#EF4444', '#10B981', '#3B82F6', '#A855F7', '#FDE68A', '#fff'];
            for (let i = 0; i < (big ? 180 : 90); i++) w.conf.push({ x: Wd / 2, y: Wd * 0.45, vx: (Math.random() - 0.5) * 520, vy: -Math.random() * 520 - 120, r: Math.random() * 6, vr: (Math.random() - 0.5) * 14, s: 6 + Math.random() * 6, c: cols[i % cols.length], l: 2.2 + Math.random() });
            w.spin = { r: a.r, pts: a.pts, c: false };
            this._whUi();
            this._whSettle(true);
        },
        // after the spin (or when the page opens on a spin not finished): claim the points, or ask where to send the credit
        async _whSettle(fresh) {
            const w = this._wh, s = w && w.spin, out = document.getElementById('whOut'), uid = this.authUid;
            if (!s || !out || !uid || w.busy) return;
            const day = w.day.s, path = 'wheelSpin/' + uid + '/' + day;
            if (s.r === 'card') {
                if (s.net) { out.innerHTML = `<div class="wh-won"><div class="wh-em">📱</div><b>كارت الرصيد بالطريق</b><span>${s.net === 'zain' ? 'زين' : 'آسيا'} · <bdi dir="ltr">${escapeHtml(s.phone || '')}</bdi></span><small>${s.st === 'sent' ? 'وصلك الكارت ✓' : 'نرسله خلال 48 ساعة'}</small></div>`; return; }
                if (out.querySelector('#whNet')) return;
                out.innerHTML = `<div class="wh-won"><div class="wh-em">🎉</div><b>مبروك! ربحت كارت رصيد</b><span>اختار شركة خطك واكتب رقمك:</span>
                    <div class="wh-net" id="whNet"><button data-n="zain" class="on">زين</button><button data-n="asia">آسيا</button></div>
                    <input id="whPh" type="tel" dir="ltr" inputmode="tel" maxlength="13" placeholder="07XX XXX XXXX" value="${escapeHtml((this.currentUser && this.currentUser.phone) || '')}">
                    <button class="wh-send" onclick="app._whCard()">أرسل</button></div>`;
                out.querySelector('#whNet').onclick = (e) => { const b = e.target.closest('button'); if (!b) return; out.querySelectorAll('#whNet button').forEach((x) => x.classList.toggle('on', x === b)); };
                return;
            }
            const pts = Number(s.pts) || 0;
            out.innerHTML = `<div class="wh-won ${pts >= 1000 ? 'big' : ''}"><div class="wh-em">${pts >= 1000 ? '💰' : pts >= 100 ? '🌟' : '⭐'}</div><b>+${pts.toLocaleString('en-US')} نقطة</b><span id="whClaim">${s.c ? 'انضافت لنقاطك' : 'جاي تنضاف لنقاطك...'}</span><small>لفتك الجاية باچر</small></div>`;
            if (s.c || w.claiming) return;
            w.claiming = true;
            try {
                const np = await this.addPointsAtomic(pts, { claim: true, extra: { [path + '/c']: true, ['users/' + uid + '/pc']: path } });
                const el = document.getElementById('whClaim');
                if (np === null) { if (el) el.textContent = 'ما انضافت هسه، تنضاف لمن ترجع تفتح الصفحة'; }
                else {
                    s.c = true; if (el) el.textContent = 'انضافت لنقاطك ✓';
                    try { this.addWalletTransaction({ title: 'عجلة الحظ', amount: '+' + pts + ' نقطة', isNegative: false, icon: 'gift', iconColor: '#A855F7', iconBg: 'bg-primary/10' }); } catch (e) {}
                    if (fresh) this.showToast('مبروك! +' + pts + ' نقطة');
                }
            } finally { w.claiming = false; }
        },
        async _whCard() {
            const w = this._wh, uid = this.authUid, out = document.getElementById('whOut');
            if (!w || !uid || !out) return;
            const net = (out.querySelector('#whNet button.on') || {}).dataset ? out.querySelector('#whNet button.on').dataset.n : 'zain';
            let ph = String((out.querySelector('#whPh') || {}).value || '').replace(/[٠-٩]/g, (c) => '٠١٢٣٤٥٦٧٨٩'.indexOf(c)).replace(/\D/g, '');
            if (ph.startsWith('964')) ph = '0' + ph.slice(3); if (ph.startsWith('7')) ph = '0' + ph;
            if (!/^07\d{9}$/.test(ph)) { this.showToast('اكتب رقمك صحيح: 11 رقم يبدي بـ 07'); return; }
            const path = 'wheelSpin/' + uid + '/' + w.day.s, { ref, update } = window.firebaseDbHelpers;
            try { await update(ref(window.firebaseDb, path), { net, phone: ph }); this.showToast('وصلنا رقمك، الكارت بالطريق'); }
            catch (e) { this.showToast('ما انرسل، جرب مرة ثانية'); }
        },
    });
})();
