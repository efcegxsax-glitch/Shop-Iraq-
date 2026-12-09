// الفصل السادس: الفيزياء الحديثة. Simulations: black-body radiation (Planck's curves and Wien's law), the photoelectric
// effect (threshold, stopping potential, intensity), Compton scattering, and Bohr's hydrogen atom with its spectral lines.
import { stage, canvas2d, sliders, choice, readouts, note, plot } from './ui.js';

const H = 6.63e-34, C = 3e8, KB = 1.38e-23, EV = 1.6e-19, ME = 9.11e-31, TAU = Math.PI * 2;
const visColor = (nm, a = 1) => {
    if (nm < 380 || nm > 750) return `rgba(203,213,225,${a})`;
    let r = 0, g = 0, b = 0;
    if (nm < 440) { r = (440 - nm) / 60; b = 1; } else if (nm < 490) { g = (nm - 440) / 50; b = 1; } else if (nm < 510) { g = 1; b = (510 - nm) / 20; } else if (nm < 580) { r = (nm - 510) / 70; g = 1; } else if (nm < 645) { r = 1; g = (645 - nm) / 65; } else r = 1;
    return `rgba(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)},${a})`;
};

// ---------- 1. black-body radiation ----------
function bbMount(box, kit) {
    const st = stage(box, 270);
    const ctl = sliders(box, [{ k: 'T', t: 'درجة الحرارة T', min: 1500, max: 9000, step: 100, v: 5000, fmt: (x) => x + ' K' }], () => show());
    const out = readouts(box);
    const show = () => { const lm = 2.898e-3 / ctl.vals.T; out.set([['الطول الموجي الأعظم λmax', (lm * 1e9).toFixed(0) + ' nm'], ['منطقته', lm < 4e-7 ? 'فوق البنفسجية' : lm < 7e-7 ? 'مرئي' : 'تحت الحمراء'], ['قانون فين', 'λmax T = 2.898×10⁻³ m·K']]); };
    show();
    note(box, 'كلما زادت درجة الحرارة زادت الطاقة المشعة (المساحة تحت المنحني) وانزاحت القمة نحو الأطوال الموجية الأقصر، فيتغير لون الجسم من الأحمر للأبيض المزرق.');
    const planck = (l, T) => (2 * H * C * C) / (l ** 5) / (Math.exp(H * C / (l * KB * T)) - 1);
    const cv = canvas2d(st, (g, W, Hh) => {
        const T = ctl.vals.T, Tm = 9000, ymax = planck(2.898e-3 / Tm, Tm) * 1.05;
        // the visible band behind the curve
        const gx = 34, gw = W - 120, gy = 20, gh = Hh - 50, X = (nm) => gx + nm / 3000 * gw;
        const grd = g.createLinearGradient(X(400), 0, X(700), 0); [400, 470, 530, 580, 620, 700].forEach((nm, i) => grd.addColorStop(i / 5, visColor(nm, 0.25))); g.fillStyle = grd; g.fillRect(X(400), gy, X(700) - X(400), gh);
        const curve = (TT, c, w) => { const pts = []; for (let nm = 50; nm <= 3000; nm += 20) pts.push([nm, planck(nm * 1e-9, TT)]); return { c, pts, w }; };
        const ser = [3000, 4000, 6000].filter((x) => Math.abs(x - T) > 300).map((x) => curve(x, 'rgba(148,163,184,.45)', 1.2)); ser.push(curve(T, '#F59E0B', 2.6));
        const P = plot(g, gx, gy, gw, gh, { xs: [0, 3000], ys: [0, ymax], series: ser, xl: 'λ (nm)', yl: 'الشدة' });
        const lm = 2.898e-3 / T * 1e9; g.strokeStyle = '#FDE68A'; g.setLineDash([3, 3]); g.beginPath(); g.moveTo(P.X(lm), gy); g.lineTo(P.X(lm), gy + gh); g.stroke(); g.setLineDash([]);
        // the glowing body
        const t = Math.min(1, (T - 1500) / 7500), bx = W - 46, by = Hh / 2;
        const col = T < 3000 ? `rgb(${200 + t * 200},${40 + t * 300},20)` : T < 6000 ? `rgb(255,${150 + t * 100},${60 + t * 180})` : `rgb(${235 - t * 40},${235},255)`;
        const gl = g.createRadialGradient(bx, by, 4, bx, by, 40); gl.addColorStop(0, col); gl.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = gl; g.beginPath(); g.arc(bx, by, 40, 0, TAU); g.fill();
        g.fillStyle = col; g.beginPath(); g.arc(bx, by, 16, 0, TAU); g.fill();
        st.hud(['λmax = ' + lm.toFixed(0) + ' nm']);
    });
    return () => cv.stop();
}

// ---------- 2. the photoelectric effect ----------
function peMount(box, kit) {
    const st = stage(box, 270);
    const METALS = { Cs: ['السيزيوم', 2.14], Na: ['الصوديوم', 2.28], Zn: ['الخارصين', 4.31], Cu: ['النحاس', 4.7] };
    let metal = 'Na';
    const ctl = sliders(box, [
        { k: 'lam', t: 'الطول الموجي λ', min: 150, max: 700, step: 5, v: 400, fmt: (x) => x + ' nm' },
        { k: 'I', t: 'شدة الضوء', min: 0, max: 100, step: 5, v: 60, fmt: (x) => x + ' %' },
    ], (v, k) => { if (k === 'I') kit.tip(st.el, 'الشدة تغير عدد الإلكترونات بس، مو طاقتها'); else kit.tip(st.el, calc().ke > 0 ? 'تردد الضوء أكبر من تردد العتبة: تنبعث إلكترونات' : 'تردد الضوء أقل من تردد العتبة: ما تنبعث إلكترونات مهما كانت الشدة'); show(); });
    choice(box, Object.keys(METALS).map((k) => [k, METALS[k][0]]), 'Na', (k) => { metal = k; show(); });
    const out = readouts(box);
    const calc = () => { const W = METALS[metal][1], E = H * C / (ctl.vals.lam * 1e-9) / EV; return { W, E, ke: E - W, l0: H * C / (W * EV) }; };
    const show = () => { const r = calc(); out.set([['طاقة الفوتون hf', r.E.toFixed(2) + ' eV'], ['دالة الشغل W', r.W.toFixed(2) + ' eV'], ['KEmax = hf − W', r.ke > 0 ? r.ke.toFixed(2) + ' eV' : 'ما تنبعث'], ['جهد الإيقاف Vs', r.ke > 0 ? r.ke.toFixed(2) + ' V' : '—'], ['طول موجة العتبة λ₀', (r.l0 * 1e9).toFixed(0) + ' nm'], ['تردد العتبة f₀', kit.si(r.W * EV / H, 'Hz')]]); };
    show();
    const els = [];
    const cv = canvas2d(st, (g, W, Hh, dt) => {
        const r = calc(), lam = ctl.vals.lam, I = ctl.vals.I / 100;
        // tube
        g.strokeStyle = 'rgba(203,213,225,.5)'; g.lineWidth = 2; g.beginPath(); g.roundRect(40, 60, W - 80, Hh - 110, 40); g.stroke();
        g.fillStyle = '#94A3B8'; g.fillRect(64, 90, 12, Hh - 170); g.fillStyle = '#CBD5E1'; g.fillRect(W - 78, 90, 8, Hh - 170);
        g.fillStyle = '#94A3B8'; g.font = '600 10px system-ui'; g.textAlign = 'center'; g.fillText(METALS[metal][0], 70, 84); g.fillText('المجمع', W - 74, 84);
        // light beam
        const col = visColor(lam, 0.25 + 0.6 * I);
        g.fillStyle = col; g.beginPath(); g.moveTo(W - 40, 16); g.lineTo(W - 10, 16); g.lineTo(78, Hh / 2 + 30); g.lineTo(78, Hh / 2 - 30); g.fill();
        if (lam < 380) { g.fillStyle = '#C4B5FD'; g.fillText('فوق بنفسجي', W - 60, 12); }
        // electrons
        if (r.ke > 0 && Math.random() < I * 0.6) els.push({ x: 80, y: Hh / 2 + (Math.random() - 0.5) * 60, v: 40 + Math.sqrt(r.ke) * 90 });
        for (let i = els.length - 1; i >= 0; i--) { const e = els[i]; e.x += e.v * dt; if (e.x > W - 80) { els.splice(i, 1); continue; } g.fillStyle = '#60A5FA'; g.beginPath(); g.arc(e.x, e.y, 3.2, 0, TAU); g.fill(); }
        // the current meter
        const cur = r.ke > 0 ? I : 0;
        g.fillStyle = '#334155'; g.fillRect(W / 2 - 60, Hh - 34, 120, 10); g.fillStyle = '#34D399'; g.fillRect(W / 2 - 60, Hh - 34, 120 * cur, 10);
        g.fillStyle = '#94A3B8'; g.fillText('التيار الكهروضوئي', W / 2, Hh - 40); g.textAlign = 'start';
        st.hud(['hf = ' + r.E.toFixed(2) + ' eV', r.ke > 0 ? 'تنبعث إلكترونات' : 'ما تنبعث']);
    });
    return () => cv.stop();
}

// ---------- 3. Compton scattering ----------
function comptonMount(box, kit) {
    const st = stage(box, 250);
    const ctl = sliders(box, [{ k: 'th', t: 'زاوية الاستطارة θ', min: 0, max: 180, step: 5, v: 90, fmt: (x) => x + '°' }, { k: 'l', t: 'الطول الموجي الساقط', min: 1, max: 100, step: 1, v: 20, fmt: (x) => x + ' pm' }], () => show());
    const out = readouts(box);
    const lc = H / (ME * C);
    const show = () => { const { th, l } = ctl.vals, dl = lc * (1 - Math.cos(th * Math.PI / 180)); out.set([['الزيادة بالطول الموجي Δλ', (dl * 1e12).toFixed(3) + ' pm'], ['الطول الموجي المستطار', (l + dl * 1e12).toFixed(2) + ' pm'], ['طاقة الفوتون الساقط', kit.si(H * C / (l * 1e-12) / EV, 'eV')], ['طاقة المستطار', kit.si(H * C / ((l * 1e-12) + dl) / EV, 'eV')]]); };
    show();
    note(box, 'الفوتون يصطدم بإلكترون حر ويعطيه جزء من طاقته وزخمه، فيقل تردد الفوتون ويزيد طوله الموجي. هذا يثبت الطبيعة الجسيمية للضوء.');
    let ph = 0;
    const cv = canvas2d(st, (g, W, Hh, dt) => {
        ph = (ph + dt * 0.45) % 1;
        const th = ctl.vals.th * Math.PI / 180, cx = W * 0.45, cy = Hh / 2;
        const wave = (x0, y0, ang, len, k, c, frac) => { g.save(); g.translate(x0, y0); g.rotate(ang); g.strokeStyle = c; g.lineWidth = 2.2; g.beginPath(); for (let s = 0; s <= len * frac; s += 2) { const y = 7 * Math.sin(s * k); s ? g.lineTo(s, y) : g.moveTo(s, y); } g.stroke(); g.restore(); };
        const inF = Math.min(1, ph * 2), outF = Math.max(0, ph * 2 - 1);
        wave(16, cy, 0, cx - 16, 0.3, '#A78BFA', inF);
        g.fillStyle = '#60A5FA'; const ex = cx + (outF > 0 ? Math.cos(-(Math.PI - th) / 2 - 0.4) * outF * 90 : 0), ey = cy + (outF > 0 ? Math.sin((Math.PI - th) / 2 + 0.3) * outF * 80 : 0);
        g.beginPath(); g.arc(ex, ey, 7, 0, TAU); g.fill(); g.fillStyle = '#fff'; g.font = '700 9px system-ui'; g.textAlign = 'center'; g.fillText('e', ex, ey + 3);
        if (outF > 0) wave(cx, cy, -th, 150, 0.3 / (1 + 0.6 * (1 - Math.cos(th))), '#F472B6', outF);
        g.strokeStyle = 'rgba(148,163,184,.4)'; g.setLineDash([3, 3]); g.beginPath(); g.moveTo(cx, cy); g.lineTo(cx + 120, cy); g.stroke(); g.setLineDash([]);
        g.strokeStyle = '#FDE68A'; g.beginPath(); g.arc(cx, cy, 30, -th, 0); g.stroke(); g.fillStyle = '#FDE68A'; g.fillText('θ', cx + 38 * Math.cos(-th / 2), cy + 38 * Math.sin(-th / 2) + 4); g.textAlign = 'start';
        st.hud(['Δλ = ' + (lc * (1 - Math.cos(th)) * 1e12).toFixed(2) + ' pm']);
    });
    return () => cv.stop();
}

// ---------- 4. Bohr's hydrogen atom ----------
function bohrMount(box, kit) {
    const st = stage(box, 290);
    const ctl = sliders(box, [{ k: 'ni', t: 'من المستوى n', min: 2, max: 6, step: 1, v: 3, fmt: (x) => x }, { k: 'nf', t: 'إلى المستوى n', min: 1, max: 5, step: 1, v: 2, fmt: (x) => x }], (v) => { if (v.nf >= v.ni) { ctl.set('nf', v.ni - 1); } jump(); show(); });
    const out = readouts(box);
    const En = (n) => -13.6 / (n * n);
    const series = (nf) => ['', 'ليمان (فوق بنفسجية)', 'بالمر (مرئية)', 'باشن (تحت حمراء)', 'براكت (تحت حمراء)', 'فوند (تحت حمراء)'][nf];
    const show = () => { const { ni, nf } = ctl.vals, dE = En(ni) - En(nf), l = H * C / (dE * EV); out.set([['طاقة المستوى الابتدائي', En(ni).toFixed(2) + ' eV'], ['طاقة المستوى النهائي', En(nf).toFixed(2) + ' eV'], ['طاقة الفوتون المنبعث', dE.toFixed(2) + ' eV'], ['الطول الموجي', (l * 1e9).toFixed(1) + ' nm'], ['المتسلسلة', series(nf)], ['نصف قطر المدار rₙ = n²r₁', (ctl.vals.ni ** 2 * 0.053).toFixed(3) + ' nm']]); };
    show();
    note(box, 'الإلكترون ما يشع وهو بمداره المسموح. لمن ينتقل من مستوى أعلى لأوطأ يبعث فوتون طاقته تساوي الفرق بين الطاقتين: hf = Eᵢ − E_f.');
    let t0 = 0, n = 3;
    const jump = () => { t0 = performance.now() / 1000; n = ctl.vals.ni; };
    jump();
    const cv = canvas2d(st, (g, W, Hh, dt, t) => {
        const { ni, nf } = ctl.vals, cx = W * 0.34, cy = Hh / 2, k = Math.min(Hh / 2 - 12, W * 0.3) / 36;
        const r = (m) => m * m * k;
        for (let m = 1; m <= 6; m++) { g.strokeStyle = m === ni || m === nf ? 'rgba(253,230,138,.7)' : 'rgba(148,163,184,.25)'; g.lineWidth = 1; g.beginPath(); g.arc(cx, cy, Math.max(6, r(m)), 0, TAU); g.stroke(); }
        g.fillStyle = '#EF4444'; g.beginPath(); g.arc(cx, cy, 5, 0, TAU); g.fill();
        const el = t - t0, cur = el < 1.6 ? ni : nf, a = t * (6 / (cur * cur)), rr = Math.max(6, r(cur));
        g.fillStyle = '#60A5FA'; g.beginPath(); g.arc(cx + rr * Math.cos(a), cy + rr * Math.sin(a), 4.5, 0, TAU); g.fill();
        const dE = En(ni) - En(nf), lnm = H * C / (dE * EV) * 1e9;
        if (el > 1.6 && el < 4) { const d = (el - 1.6) * 120; g.strokeStyle = visColor(lnm, 1); g.lineWidth = 2.2; g.beginPath(); for (let s = 0; s <= 70; s += 2) { const x = cx + rr + 8 + d + s, y = cy - 30 + 6 * Math.sin(s * 0.5); s ? g.lineTo(x, y) : g.moveTo(x, y); } g.stroke(); }
        if (el > 5) t0 = t;
        // the energy-level diagram on the right
        // an energy E (eV, −13.6 to 0) as a height: the ground level at the bottom, 0 eV at the top
        const lx = W * 0.72, lw = W * 0.22, yOf = (E) => Hh - 26 - (Hh - 50) * (1 + E / 13.6);
        g.font = '600 10px system-ui';
        for (let m = 1; m <= 6; m++) { const y = yOf(En(m)); g.strokeStyle = m === ni || m === nf ? '#FDE68A' : '#475569'; g.lineWidth = 2; g.beginPath(); g.moveTo(lx, y); g.lineTo(lx + lw, y); g.stroke(); if (m <= 4) { g.fillStyle = '#94A3B8'; g.fillText('n=' + m, lx - 30, y + 3); } }
        const y1 = yOf(En(ni)), y2 = yOf(En(nf));
        g.strokeStyle = visColor(lnm, 1); g.fillStyle = g.strokeStyle; g.lineWidth = 2.5; g.beginPath(); g.moveTo(lx + lw / 2, y1); g.lineTo(lx + lw / 2, y2 - 6); g.stroke(); g.beginPath(); g.moveTo(lx + lw / 2, y2); g.lineTo(lx + lw / 2 - 5, y2 - 9); g.lineTo(lx + lw / 2 + 5, y2 - 9); g.fill();
        st.hud([ni + ' → ' + nf, lnm.toFixed(0) + ' nm']);
    });
    return () => cv.stop();
}

const fr = (a, b) => `<span class="fr"><span>${a}</span><span>${b}</span></span>`;
const laws = [
    { g: 'إشعاع الجسم الأسود وتكميم الطاقة', l: [
        { t: 'فرضية بلانك: طاقة الكم (الفوتون)', f: 'E = h f = ' + fr('h c', 'λ'), s: '<b>h</b> = 6.63×10⁻³⁴ J·s ثابت بلانك · الطاقة تمتص وتنبعث بكمات: E = n h f', star: 1, c: [['λ', 'nm', 500]], fn: (l) => (H * C / (l * 1e-9) / EV).toFixed(3) + ' eV' },
        { t: 'قانون فين للإزاحة', f: 'λ<sub>max</sub> T = 2.898 × 10<sup>−3</sup> m·K', s: '<b>T</b> درجة الحرارة المطلقة (K)', star: 1, c: [['T', 'K', 5800]], fn: (t) => (2.898e-3 / t * 1e9).toFixed(1) + ' nm' },
    ] },
    { g: 'الظاهرة الكهروضوئية', l: [
        { t: 'معادلة آينشتاين الكهروضوئية', f: 'KE<sub>max</sub> = h f − W', s: '<b>W</b> دالة الشغل للفلز · الشدة تزيد عدد الإلكترونات مو طاقتها', star: 1, c: [['λ', 'nm', 300], ['W', 'eV', 2.28]], fn: (l, w) => { const k = H * C / (l * 1e-9) / EV - w; return k > 0 ? k.toFixed(3) + ' eV' : 'ما تنبعث'; } },
        { t: 'دالة الشغل وتردد العتبة', f: 'W = h f<sub>0</sub> = ' + fr('h c', 'λ<sub>0</sub>'), star: 1, c: [['W', 'eV', 2.28]], fn: (w) => 'f₀ = ' + (w * EV / H / 1e14).toFixed(2) + '×10¹⁴ Hz · λ₀ = ' + (H * C / (w * EV) * 1e9).toFixed(0) + ' nm' },
        { t: 'جهد الإيقاف', f: 'KE<sub>max</sub> = e V<sub>s</sub>', s: '<b>V<sub>s</sub></b> أقل جهد عكسي يوقف أسرع الإلكترونات', star: 1, c: [['KE', 'eV', 1.5]], fn: (k) => k.toFixed(2) + ' V' },
    ] },
    { g: 'الطبيعة الثنائية', l: [
        { t: 'زخم الفوتون', f: 'p = ' + fr('h', 'λ') + ' = ' + fr('E', 'c'), c: [['λ', 'nm', 500]], fn: (l) => (H / (l * 1e-9)).toExponential(3) + ' kg·m/s' },
        { t: 'ظاهرة كومبتن', f: 'Δλ = ' + fr('h', 'm<sub>e</sub> c') + ' (1 − cos θ)', s: '<b>h/m<sub>e</sub>c</b> = 2.43×10⁻¹² m طول موجة كومبتن', star: 1, c: [['θ', '°', 90]], fn: (t) => (H / (ME * C) * (1 - Math.cos(t * Math.PI / 180)) * 1e12).toFixed(3) + ' pm' },
        { t: 'طول موجة دي برولي', f: 'λ = ' + fr('h', 'm v') + ' = ' + fr('h', 'p'), s: 'كل جسيم متحرك تصاحبه موجة', star: 1, c: [['m', '×10⁻³¹ kg', 9.11], ['v', '×10⁶ m/s', 2]], fn: (m, v) => (H / (m * 1e-31 * v * 1e6) * 1e9).toFixed(4) + ' nm' },
        { t: 'إلكترون معجل بفرق جهد', f: 'λ = ' + fr('h', '√(2 m e V)'), c: [['V', 'V', 100]], fn: (v) => (H / Math.sqrt(2 * ME * EV * v) * 1e9).toFixed(4) + ' nm' },
        { t: 'مبدأ اللادقة لهايزنبرك (للاطلاع)', f: 'Δx Δp ≥ ' + fr('h', '4π'), s: 'ما نكدر نعيّن موقع الجسيم وزخمه بنفس الوقت بدقة تامة' },
    ] },
    { g: 'ذرة بور والأطياف', l: [
        { t: 'طاقة المستوى في ذرة الهيدروجين', f: 'E<sub>n</sub> = − ' + fr('13.6', 'n<sup>2</sup>') + ' eV', s: '<b>n</b> = 1, 2, 3, ... · المستوى الأرضي n = 1', star: 1, c: [['n', '', 2]], fn: (n) => (-13.6 / (n * n)).toFixed(3) + ' eV' },
        { t: 'طاقة الفوتون المنبعث', f: 'h f = E<sub>i</sub> − E<sub>f</sub>', star: 1, c: [['ni', '', 3], ['nf', '', 2]], fn: (a, b) => { const d = 13.6 / (b * b) - 13.6 / (a * a); return d > 0 ? d.toFixed(3) + ' eV · ' + (H * C / (d * EV) * 1e9).toFixed(1) + ' nm' : '—'; } },
        { t: 'نصف قطر المدار', f: 'r<sub>n</sub> = n<sup>2</sup> r<sub>1</sub>', s: '<b>r₁</b> = 0.053 nm نصف قطر بور', c: [['n', '', 3]], fn: (n) => (n * n * 0.053).toFixed(3) + ' nm' },
        { t: 'الليزر', f: 'انبعاث محفّز + توزيع معكوس', n: 'فوتون ساقط طاقته تساوي فرق المستويين يحفز الذرة المثارة فتبعث فوتون مطابق له بالتردد والطور والاتجاه. ضوء الليزر: أحادي اللون، متشاكه، شديد، ومتوازي.' },
    ] },
];
const acts = [
    { t: 'نشاط: لون الجسم الساخن', tools: 'سلك تنكستن، مصدر فولطية متغير', steps: ['مرر تيار صغير بالسلك: يسخن بدون ما يضوي (يشع تحت الحمراء).', 'زيد التيار: يحمر، وبعدين يبرتقل، وبعدين يبيض.'], res: 'كلما زادت درجة الحرارة انزاحت قمة الإشعاع لأطوال موجية أقصر (قانون فين).', sim: 'bb' },
    { t: 'نشاط: الظاهرة الكهروضوئية بالكشاف الكهربائي', tools: 'كشاف كهربائي، صفيحة خارصين نظيفة، مصباح أشعة فوق بنفسجية، مصباح ضوء مرئي قوي', steps: ['اشحن الكشاف بشحنة سالبة وضع عليه صفيحة الخارصين.', 'سلّط عليها ضوء مرئي قوي: الورقتان ما تتغيران.', 'سلّط أشعة فوق بنفسجية حتى لو ضعيفة: الورقتان تنطبقان تدريجياً.'], res: 'الإلكترونات تنبعث بس لمن تردد الضوء أكبر من تردد العتبة، مهما كانت شدة الضوء الأقل ترددا. هذا يثبت الطبيعة الجسيمية للضوء.', sim: 'pe' },
    { t: 'نشاط: الطيف الخطي للهيدروجين', tools: 'أنبوب تفريغ فيه غاز هيدروجين، مطياف (أو محزز حيود)', steps: ['شغّل الأنبوب وانظر للضوء خلال المطياف.', 'تشوف خطوط ملونة منفصلة (أحمر، أزرق مخضر، بنفسجي) بدل طيف مستمر.'], res: 'كل خط يقابل انتقال الإلكترون بين مستويين، وطاقة الفوتون hf = Eᵢ − E_f. الخطوط المرئية هي متسلسلة بالمر.', sim: 'bohr' },
];
const quiz = [
    { q: 'زيادة شدة الضوء الساقط على فلز (تردده أكبر من تردد العتبة) تؤدي إلى زيادة:', o: ['الطاقة الحركية العظمى للإلكترونات', 'عدد الإلكترونات المنبعثة', 'دالة الشغل'], a: 1, w: 'الشدة تعني عدد فوتونات أكثر، وكل فوتون يحرر إلكترون واحد بنفس الطاقة.' },
    { q: 'فلز دالة شغله 2 eV سقط عليه ضوء طاقة فوتونه 5 eV. جهد الإيقاف:', o: ['3 V', '7 V', '2.5 V'], a: 0, w: 'KEmax = 5 − 2 = 3 eV، و eVs = KEmax فـ Vs = 3 V.' },
    { q: 'حسب قانون فين، إذا تضاعفت درجة الحرارة المطلقة فإن λmax:', o: ['يتضاعف', 'يقل للنصف', 'يبقى ثابتاً'], a: 1, w: 'λmax T ثابت، فـ λmax يتناسب عكسياً مع T.' },
    { q: 'في ظاهرة كومبتن، الطول الموجي للفوتون المستطار يكون:', o: ['أقصر من الساقط', 'أطول من الساقط', 'مساوياً للساقط'], a: 1, w: 'الفوتون يفقد جزء من طاقته للإلكترون فيقل تردده ويطول طوله الموجي.' },
    { q: 'أكبر زيادة في الطول الموجي بظاهرة كومبتن تحصل عند زاوية استطارة:', o: ['0°', '90°', '180°'], a: 2, w: '1 − cos 180° = 2 أعظم قيمة.' },
    { q: 'طاقة الإلكترون في المستوى n = 2 لذرة الهيدروجين:', o: ['−3.4 eV', '−6.8 eV', '−13.6 eV'], a: 0, w: 'E = −13.6/4 = −3.4 eV.' },
    { q: 'انتقال الإلكترون من n = 3 إلى n = 2 يعطي خطاً في متسلسلة:', o: ['ليمان', 'بالمر', 'باشن'], a: 1, w: 'كل الانتقالات اللي تنتهي بالمستوى الثاني تنتمي لمتسلسلة بالمر (المرئية).' },
    { q: 'طول موجة دي برولي لجسيم يتناسب:', o: ['طردياً مع زخمه', 'عكسياً مع زخمه', 'طردياً مع كتلته'], a: 1, w: 'λ = h/p.' },
];

export default {
    sims: [
        { id: 'bb', t: 'إشعاع الجسم الأسود', d: 'منحنيات بلانك وقانون فين: غيّر درجة الحرارة.', mount: bbMount },
        { id: 'pe', t: 'الظاهرة الكهروضوئية', d: 'اختار الفلز وطول موجة الضوء وشدته، وشوف تنبعث إلكترونات لو لا.', mount: peMount },
        { id: 'compton', t: 'ظاهرة كومبتن', d: 'فوتون يصطدم بإلكترون ويستطار بطول موجي أطول.', mount: comptonMount },
        { id: 'bohr', t: 'ذرة بور والطيف', d: 'اختار الانتقال بين المستويات وشوف الفوتون المنبعث ولونه.', mount: bohrMount },
    ],
    laws, acts, quiz,
};
