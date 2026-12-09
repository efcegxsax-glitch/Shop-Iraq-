// الفصل الثالث: التيار المتناوب. Simulations: the three single elements (R, L, C) with their rotating phasors and waves,
// the series RLC circuit (reactances, impedance, phase angle, power factor) with its resonance curve, and the effective
// (rms) value of an alternating current.
import { stage, canvas2d, sliders, choice, readouts, note, plot } from './ui.js';

const TAU = Math.PI * 2;
const arrow = (g, x0, y0, x1, y1, c, w = 2.5) => {
    g.strokeStyle = c; g.fillStyle = c; g.lineWidth = w;
    g.beginPath(); g.moveTo(x0, y0); g.lineTo(x1, y1); g.stroke();
    const a = Math.atan2(y1 - y0, x1 - x0), L = Math.hypot(x1 - x0, y1 - y0); if (L < 4) return;
    g.beginPath(); g.moveTo(x1, y1); g.lineTo(x1 - 9 * Math.cos(a - 0.42), y1 - 9 * Math.sin(a - 0.42)); g.lineTo(x1 - 9 * Math.cos(a + 0.42), y1 - 9 * Math.sin(a + 0.42)); g.fill();
};

// ---------- 1. one element at a time: phase between voltage and current ----------
function phaseMount(box, kit) {
    const st = stage(box, 270);
    let el = 'R';
    const PH = { R: 0, L: -Math.PI / 2, C: Math.PI / 2 };   // the current's phase relative to the voltage
    const TXT = { R: 'مقاومة صرف: التيار والفولطية بطور واحد (زاوية الطور صفر)', L: 'محث صرف: التيار يتخلف عن الفولطية بزاوية 90°', C: 'متسعة صرف: التيار يتقدم على الفولطية بزاوية 90°' };
    choice(box, [['R', 'مقاومة R'], ['L', 'محث L'], ['C', 'متسعة C']], 'R', (k) => { el = k; kit.tip(st.el, TXT[k]); });
    const ctl = sliders(box, [{ k: 'f', t: 'سرعة العرض', min: 0.1, max: 1, step: 0.05, v: 0.35, fmt: (x) => x.toFixed(2) + ' Hz' }]);
    note(box, 'الطور الدوار (السهم) طوله القيمة العظمى، وإسقاطه العمودي القيمة الآنية. الأحمر الفولطية والأزرق التيار.');
    let th = 0;
    const cv = canvas2d(st, (g, W, H, dt) => {
        th += TAU * ctl.vals.f * dt;
        const cx = 78, cy = H / 2 + 8, r = 52, ph = PH[el];
        g.strokeStyle = '#334155'; g.lineWidth = 1; g.beginPath(); g.arc(cx, cy, r, 0, TAU); g.stroke();
        g.beginPath(); g.moveTo(cx - r - 8, cy); g.lineTo(cx + r + 8, cy); g.moveTo(cx, cy - r - 8); g.lineTo(cx, cy + r + 8); g.stroke();
        const vx = cx + r * Math.cos(th), vy = cy - r * Math.sin(th), ix = cx + r * 0.72 * Math.cos(th + ph), iy = cy - r * 0.72 * Math.sin(th + ph);
        arrow(g, cx, cy, vx, vy, '#F87171', 3); arrow(g, cx, cy, ix, iy, '#60A5FA', 3);
        // the waves, drawn from the phasors' projections
        const x0 = cx + r + 26, w = W - x0 - 14;
        g.strokeStyle = '#334155'; g.beginPath(); g.moveTo(x0, cy); g.lineTo(x0 + w, cy); g.stroke();
        const wave = (amp, p, c) => { g.strokeStyle = c; g.lineWidth = 2.2; g.beginPath(); for (let i = 0; i <= w; i += 2) { const a = th - (i / w) * TAU * 1.5 + p, y = cy - amp * Math.sin(a); i ? g.lineTo(x0 + i, y) : g.moveTo(x0 + i, y); } g.stroke(); };
        wave(r, 0, '#F87171'); wave(r * 0.72, ph, '#60A5FA');
        g.setLineDash([3, 3]); g.strokeStyle = 'rgba(248,113,113,.5)'; g.beginPath(); g.moveTo(vx, vy); g.lineTo(x0, vy); g.stroke(); g.strokeStyle = 'rgba(96,165,250,.5)'; g.beginPath(); g.moveTo(ix, iy); g.lineTo(x0, iy); g.stroke(); g.setLineDash([]);
        g.font = '700 12px system-ui'; g.fillStyle = '#F87171'; g.fillText('V', x0 + 4, H - 14); g.fillStyle = '#60A5FA'; g.fillText('I', x0 + 18, H - 14);
        st.hud([el === 'R' ? 'φ = 0°' : el === 'L' ? 'I يتخلف 90°' : 'I يتقدم 90°']);
    });
    return () => cv.stop();
}

// ---------- 2. the series RLC circuit and resonance ----------
function rlcMount(box, kit) {
    const st = stage(box, 300);
    const ctl = sliders(box, [
        { k: 'R', t: 'المقاومة R', min: 5, max: 200, step: 5, v: 40, fmt: (x) => x + ' Ω' },
        { k: 'L', t: 'المحث L', min: 10, max: 500, step: 10, v: 100, fmt: (x) => x + ' mH' },
        { k: 'C', t: 'المتسعة C', min: 5, max: 200, step: 5, v: 50, fmt: (x) => x + ' µF' },
        { k: 'f', t: 'التردد f', min: 10, max: 200, step: 1, v: 50, fmt: (x) => x + ' Hz' },
        { k: 'V', t: 'فولطية المصدر (مؤثرة)', min: 10, max: 240, step: 10, v: 100, fmt: (x) => x + ' V' },
    ], (v, k) => { const r = calc(v); if (Math.abs(r.XL - r.XC) / r.Z < 0.03) kit.tip(st.el, 'رنين! X_L = X_C فالمعاوقة أصغر ما يمكن = R والتيار أعظم ما يمكن'); else if (k === 'f') kit.tip(st.el, r.XL > r.XC ? 'X_L > X_C: الدائرة حثية، التيار يتخلف عن الفولطية' : 'X_C > X_L: الدائرة سعوية، التيار يتقدم على الفولطية'); show(); });
    const out = readouts(box);
    const calc = (v) => {
        const w = TAU * v.f, L = v.L * 1e-3, C = v.C * 1e-6, XL = w * L, XC = 1 / (w * C), Z = Math.hypot(v.R, XL - XC), I = v.V / Z, phi = Math.atan2(XL - XC, v.R);
        return { XL, XC, Z, I, phi, fr: 1 / (TAU * Math.sqrt(L * C)), pf: v.R / Z, P: I * I * v.R };
    };
    const show = () => {
        const r = calc(ctl.vals);
        out.set([['الرادة الحثية X_L', r.XL.toFixed(1) + ' Ω'], ['الرادة السعوية X_C', r.XC.toFixed(1) + ' Ω'], ['المعاوقة Z', r.Z.toFixed(1) + ' Ω'], ['التيار I (مؤثر)', kit.si(r.I, 'A')], ['زاوية الطور φ', (r.phi * 180 / Math.PI).toFixed(1) + '°'], ['عامل القدرة cosφ', r.pf.toFixed(3)], ['القدرة الحقيقية', kit.si(r.P, 'W')], ['تردد الرنين f_r', r.fr.toFixed(1) + ' Hz']]);
    };
    show();
    note(box, 'فوق: مخطط الأطوار للفولطيات (V_R، V_L، V_C والمحصلة). تحت: منحني الرنين، التيار مع التردد، والنقطة تردد المصدر هسه.');
    const cv = canvas2d(st, (g, W, H) => {
        const v = ctl.vals, r = calc(v);
        // phasor diagram of the voltages (current along +x)
        const cx = 70, cy = 92, VR = r.I * v.R, VL = r.I * r.XL, VC = r.I * r.XC, m = Math.max(VR, VL, VC, v.V) || 1, s = 62 / m;
        g.strokeStyle = '#334155'; g.lineWidth = 1; g.beginPath(); g.moveTo(cx - 10, cy); g.lineTo(cx + 74, cy); g.moveTo(cx, cy - 74); g.lineTo(cx, cy + 74); g.stroke();
        arrow(g, cx, cy, cx + VR * s, cy, '#34D399'); arrow(g, cx, cy, cx, cy - VL * s, '#F59E0B'); arrow(g, cx, cy, cx, cy + VC * s, '#A78BFA');
        arrow(g, cx, cy, cx + VR * s, cy - (VL - VC) * s, '#F87171', 3);
        g.font = '700 11px system-ui'; g.fillStyle = '#34D399'; g.fillText('V_R', cx + VR * s + 4, cy + 14); g.fillStyle = '#F59E0B'; g.fillText('V_L', cx + 6, cy - VL * s); g.fillStyle = '#A78BFA'; g.fillText('V_C', cx + 6, cy + VC * s); g.fillStyle = '#F87171'; g.fillText('V', cx + VR * s + 6, cy - (VL - VC) * s);
        // the resonance curve
        const gx = 160, gw = W - gx - 12, gy = 22, gh = 140, fmax = 200;
        let imax = v.V / v.R; const pts = [];
        for (let f = 5; f <= fmax; f += 2) { const rr = calc({ ...v, f }); pts.push([f, rr.I]); }
        const P = plot(g, gx, gy, gw, gh, { xs: [0, fmax], ys: [0, imax * 1.1], series: [{ c: '#38BDF8', pts }], xl: 'f (Hz)', yl: 'I' });
        g.fillStyle = '#FDE68A'; g.beginPath(); g.arc(P.X(v.f), P.Y(r.I), 5, 0, TAU); g.fill();
        if (r.fr < fmax) { g.strokeStyle = 'rgba(253,230,138,.4)'; g.setLineDash([3, 3]); g.beginPath(); g.moveTo(P.X(r.fr), gy); g.lineTo(P.X(r.fr), gy + gh); g.stroke(); g.setLineDash([]); g.fillStyle = '#FDE68A'; g.font = '600 10px system-ui'; g.textAlign = 'center'; g.fillText('f_r', P.X(r.fr), gy + gh + 14); g.textAlign = 'start'; }
        // live waves of V and I underneath
        const y0 = H - 50, t = performance.now() / 1000;
        g.strokeStyle = '#334155'; g.beginPath(); g.moveTo(14, y0); g.lineTo(W - 14, y0); g.stroke();
        const wv = (amp, p, c) => { g.strokeStyle = c; g.lineWidth = 2; g.beginPath(); for (let x = 14; x <= W - 14; x += 3) { const y = y0 - amp * Math.sin((x / (W - 28)) * TAU * 2 - t * 3 + p); x > 14 ? g.lineTo(x, y) : g.moveTo(x, y); } g.stroke(); };
        wv(28, 0, '#F87171'); wv(28 * Math.min(1, r.I / imax), -r.phi, '#60A5FA');
        st.hud(['Z = ' + r.Z.toFixed(0) + ' Ω', 'φ = ' + (r.phi * 180 / Math.PI).toFixed(0) + '°', r.XL > r.XC * 1.03 ? 'حثية' : r.XC > r.XL * 1.03 ? 'سعوية' : 'رنين']);
    });
    return () => cv.stop();
}

// ---------- 3. the effective (rms) value ----------
function rmsMount(box, kit) {
    const st = stage(box, 220);
    const ctl = sliders(box, [{ k: 'Im', t: 'التيار الأعظم I_max', min: 1, max: 10, step: 0.5, v: 5, fmt: (x) => x + ' A' }, { k: 'R', t: 'المقاومة R', min: 2, max: 50, step: 1, v: 10, fmt: (x) => x + ' Ω' }], () => show());
    const out = readouts(box);
    const show = () => { const { Im, R } = ctl.vals, Ie = Im / Math.SQRT2; out.set([['التيار المؤثر I_eff', Ie.toFixed(2) + ' A'], ['الفولطية العظمى', (Im * R).toFixed(1) + ' V'], ['الفولطية المؤثرة', (Ie * R).toFixed(1) + ' V'], ['معدل القدرة', (Ie * Ie * R).toFixed(1) + ' W']]); };
    show();
    note(box, 'القيمة المؤثرة للتيار المتناوب تساوي التيار المستمر اللي يولد نفس الحرارة بنفس المقاومة وبنفس الزمن.');
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const { Im } = ctl.vals, pts = [], p2 = [];
        for (let x = 0; x <= 2; x += 0.01) { pts.push([x, Im * Math.sin(TAU * x - t)]); p2.push([x, Im * Im * Math.sin(TAU * x - t) ** 2 / 10]); }
        const P = plot(g, 34, 26, W - 50, H - 56, { xs: [0, 2], ys: [-10.5, 10.5], series: [{ c: '#60A5FA', pts }, { c: 'rgba(251,146,60,.8)', pts: p2, w: 1.5 }], xl: 't', yl: 'i' });
        g.strokeStyle = '#34D399'; g.setLineDash([5, 4]); g.lineWidth = 1.8; [1, -1].forEach((s) => { g.beginPath(); g.moveTo(34, P.Y(s * Im / Math.SQRT2)); g.lineTo(W - 16, P.Y(s * Im / Math.SQRT2)); g.stroke(); }); g.setLineDash([]);
        g.fillStyle = '#34D399'; g.font = '700 11px system-ui'; g.fillText('I_eff = 0.707 I_max', 40, P.Y(Im / Math.SQRT2) - 6);
        st.hud(['I_max = ' + Im + ' A', 'I_eff = ' + (Im / Math.SQRT2).toFixed(2) + ' A']);
    });
    return () => cv.stop();
}

const fr = (a, b) => `<span class="fr"><span>${a}</span><span>${b}</span></span>`;
const laws = [
    { g: 'القيم الآنية والمؤثرة', l: [
        { t: 'الفولطية الآنية', f: 'V = V<sub>max</sub> sin ωt', s: '<b>ω = 2πf</b>', c: [['Vmax', 'V', 311], ['f', 'Hz', 50], ['t', 'ms', 2]], fn: (v, f, t) => (v * Math.sin(TAU * f * t * 1e-3)).toFixed(2) + ' V' },
        { t: 'القيمة المؤثرة للتيار', f: 'I<sub>eff</sub> = ' + fr('I<sub>max</sub>', '√2') + ' = 0.707 I<sub>max</sub>', s: 'الأميتر والفولطميتر بدوائر التيار المتناوب يقيسون القيم المؤثرة', star: 1, c: [['Imax', 'A', 10]], fn: (i) => (i * 0.707).toFixed(3) + ' A' },
        { t: 'القيمة المؤثرة للفولطية', f: 'V<sub>eff</sub> = 0.707 V<sub>max</sub>', star: 1, c: [['Vmax', 'V', 311]], fn: (v) => (v * 0.707).toFixed(1) + ' V' },
    ] },
    { g: 'الرادة والمعاوقة', l: [
        { t: 'الرادة الحثية', f: 'X<sub>L</sub> = 2πf L = ωL', s: '<b>X<sub>L</sub></b> (Ω) تزداد بزيادة التردد · <b>L</b> (H)', n: 'بالمحث الصرف التيار يتخلف عن الفولطية بزاوية 90°.', star: 1, c: [['f', 'Hz', 50], ['L', 'mH', 100]], fn: (f, l) => (TAU * f * l * 1e-3).toFixed(2) + ' Ω' },
        { t: 'الرادة السعوية', f: 'X<sub>C</sub> = ' + fr('1', '2πf C'), s: '<b>X<sub>C</sub></b> (Ω) تقل بزيادة التردد · <b>C</b> (F)', n: 'بالمتسعة الصرف التيار يتقدم على الفولطية بزاوية 90°. والمتسعة تمنع التيار المستمر (f = 0).', star: 1, c: [['f', 'Hz', 50], ['C', 'µF', 50]], fn: (f, c) => (1 / (TAU * f * c * 1e-6)).toFixed(2) + ' Ω' },
        { t: 'المعاوقة لدائرة RLC متوالية', f: 'Z = √( R<sup>2</sup> + (X<sub>L</sub> − X<sub>C</sub>)<sup>2</sup> )', star: 1, c: [['R', 'Ω', 40], ['XL', 'Ω', 80], ['XC', 'Ω', 50]], fn: (r, a, b) => Math.hypot(r, a - b).toFixed(2) + ' Ω' },
        { t: 'التيار في الدائرة', f: 'I = ' + fr('V<sub>T</sub>', 'Z'), c: [['V', 'V', 100], ['Z', 'Ω', 50]], fn: (v, z) => (v / z).toFixed(3) + ' A' },
        { t: 'زاوية فرق الطور', f: 'tan φ = ' + fr('X<sub>L</sub> − X<sub>C</sub>', 'R'), s: 'موجبة: الدائرة حثية · سالبة: سعوية · صفر: رنين (مقاومة صرف)', star: 1, c: [['XL', 'Ω', 80], ['XC', 'Ω', 50], ['R', 'Ω', 30]], fn: (a, b, r) => (Math.atan2(a - b, r) * 180 / Math.PI).toFixed(2) + '°' },
        { t: 'فولطية المصدر من فولطيات العناصر', f: 'V<sub>T</sub> = √( V<sub>R</sub><sup>2</sup> + (V<sub>L</sub> − V<sub>C</sub>)<sup>2</sup> )', s: 'تنجمع اتجاهياً مو جبرياً', c: [['VR', 'V', 60], ['VL', 'V', 120], ['VC', 'V', 40]], fn: (r, l, c) => Math.hypot(r, l - c).toFixed(2) + ' V' },
    ] },
    { g: 'القدرة', l: [
        { t: 'القدرة الحقيقية (المستهلكة)', f: 'P<sub>real</sub> = I<sub>eff</sub> V<sub>eff</sub> cos φ = I<sup>2</sup> R', s: 'تستهلك بالمقاومة بس، المحث والمتسعة الصرفة ما يستهلكون قدرة', star: 1, c: [['I', 'A', 2], ['V', 'V', 100], ['φ', '°', 37]], fn: (i, v, p) => (i * v * Math.cos(p * Math.PI / 180)).toFixed(2) + ' W' },
        { t: 'القدرة الظاهرية', f: 'P<sub>app</sub> = I<sub>eff</sub> V<sub>eff</sub>', s: '(V·A)', c: [['I', 'A', 2], ['V', 'V', 100]], fn: (i, v) => (i * v).toFixed(2) + ' VA' },
        { t: 'عامل القدرة', f: 'Pf = cos φ = ' + fr('P<sub>real</sub>', 'P<sub>app</sub>') + ' = ' + fr('R', 'Z'), star: 1, c: [['R', 'Ω', 40], ['Z', 'Ω', 50]], fn: (r, z) => (r / z).toFixed(3) },
    ] },
    { g: 'الرنين', l: [
        { t: 'تردد الرنين', f: 'f<sub>r</sub> = ' + fr('1', '2π √(LC)'), s: 'عند الرنين <b>X<sub>L</sub> = X<sub>C</sub></b> فتصير <b>Z = R</b> أصغر ما يمكن، والتيار أعظم ما يمكن، وعامل القدرة = 1', star: 1, c: [['L', 'mH', 100], ['C', 'µF', 50]], fn: (l, c) => (1 / (TAU * Math.sqrt(l * 1e-3 * c * 1e-6))).toFixed(2) + ' Hz' },
        { t: 'عامل النوعية', f: 'Q<sub>f</sub> = ' + fr('X<sub>L</sub>', 'R') + ' = ' + fr('V<sub>L</sub>', 'V<sub>R</sub>'), s: 'عند الرنين. كلما كبر صار منحني الرنين أحدّ (انتقائية أعلى)', c: [['XL', 'Ω', 200], ['R', 'Ω', 20]], fn: (x, r) => (x / r).toFixed(2) },
    ] },
];
const acts = [
    { t: 'نشاط: الرادة الحثية', tools: 'مصباح، ملف ذو قلب حديد قابل للسحب، مصدر متناوب، مصدر مستمر', steps: ['اربط المصباح والملف على التوالي مع المصدر المستمر: المصباح يضوي بقوة.', 'بدّل للمصدر المتناوب بنفس الفولطية: إضاءة المصباح تقل.', 'دخّل القلب الحديدي بالملف: الإضاءة تقل أكثر (L زاد).'], res: 'المحث يعيق التيار المتناوب بالرادة الحثية X_L = 2πfL، وما يعيق المستمر إلا بمقاومة سلكه.', sim: 'rlc' },
    { t: 'نشاط: الرادة السعوية', tools: 'مصباح، متسعة، مصدر متناوب متغير التردد، مصدر مستمر', steps: ['اربط المصباح والمتسعة على التوالي مع المصدر المستمر: المصباح ما يضوي.', 'بدّل للمتناوب: المصباح يضوي.', 'زيد التردد: الإضاءة تزيد.'], res: 'المتسعة تمنع المستمر وتمرر المتناوب، ورادتها X_C = 1/(2πfC) تقل كلما زاد التردد أو السعة.', sim: 'rlc' },
    { t: 'نشاط: فرق الطور بين التيار والفولطية', tools: 'راسم إشارة (Oscilloscope) ثنائي القناة، مقاومة، ملف، متسعة', steps: ['اعرض فولطية المقاومة وتيارها: الموجتان متطابقتان بالطور.', 'بالملف: موجة التيار تتأخر ربع دورة عن الفولطية.', 'بالمتسعة: موجة التيار تتقدم ربع دورة.'], res: 'R: φ = 0 · L: I يتخلف 90° · C: I يتقدم 90°.', sim: 'phase' },
    { t: 'نشاط: الرنين الكهربائي', tools: 'دائرة RLC متوالية، مصدر متغير التردد، أميتر', steps: ['ثبّت الفولطية وزيد التردد تدريجياً وسجل التيار.', 'التيار يزيد لحد قيمة عظمى بتردد معين وبعدين يقل.'], res: 'عند تردد الرنين X_L = X_C، والمعاوقة أقل ما يمكن (Z = R)، والتيار أعظم. تطبيقه: انتقاء محطة الراديو.', sim: 'rlc' },
];
const quiz = [
    { q: 'تيار متناوب قيمته العظمى 10 A. قيمته المؤثرة تقريباً:', o: ['7.07 A', '14.1 A', '5 A'], a: 0, w: 'I_eff = 0.707 × 10 = 7.07 A.' },
    { q: 'إذا تضاعف تردد المصدر، فإن الرادة السعوية:', o: ['تتضاعف', 'تقل للنصف', 'تبقى ثابتة'], a: 1, w: 'X_C = 1/(2πfC) تتناسب عكسياً مع التردد.' },
    { q: 'في دائرة محث صرف، التيار:', o: ['يتقدم على الفولطية 90°', 'يتخلف عن الفولطية 90°', 'بطور واحد مع الفولطية'], a: 1, w: 'القوة الدافعة المحتثة ذاتياً تعاكس نمو التيار فيتأخر ربع دورة.' },
    { q: 'دائرة RLC فيها R = 30Ω و X_L = 80Ω و X_C = 40Ω. المعاوقة:', o: ['50 Ω', '150 Ω', '70 Ω'], a: 0, w: 'Z = √(30² + 40²) = 50 Ω.' },
    { q: 'عند الرنين في دائرة RLC متوالية، عامل القدرة يساوي:', o: ['صفر', '0.5', '1'], a: 2, w: 'X_L = X_C فـ φ = 0 و cos φ = 1، والدائرة تتصرف كمقاومة صرف.' },
    { q: 'القدرة المستهلكة في محث صرف أو متسعة صرف تساوي:', o: ['صفر', 'I²X', 'IV'], a: 0, w: 'cos 90° = 0، الطاقة تنخزن نصف دورة وترجع للمصدر بالنصف الثاني.' },
    { q: 'محث 0.1 H ومتسعة 100 µF. تردد الرنين تقريباً:', o: ['50 Hz', '159 Hz', '15.9 Hz'], a: 0, w: 'f = 1/(2π√(0.1 × 10⁻⁴)) = 1/(2π × 3.16×10⁻³) ≈ 50.3 Hz.' },
    { q: 'دائرة فيها X_C أكبر من X_L تكون:', o: ['حثية', 'سعوية', 'بحالة رنين'], a: 1, w: 'المحصلة X_L − X_C سالبة، فالتيار يتقدم على الفولطية والدائرة سعوية.' },
];

export default {
    sims: [
        { id: 'phase', t: 'R و L و C والطور', d: 'كل عنصر لوحده: الطور الدوار وموجتي الفولطية والتيار.', mount: phaseMount },
        { id: 'rlc', t: 'دائرة RLC والرنين', d: 'غيّر R و L و C والتردد، وشوف المعاوقة وزاوية الطور ومنحني الرنين.', mount: rlcMount },
        { id: 'rms', t: 'القيمة المؤثرة', d: 'ليش نقيس 0.707 من القيمة العظمى.', mount: rmsMount },
    ],
    laws, acts, quiz,
};
