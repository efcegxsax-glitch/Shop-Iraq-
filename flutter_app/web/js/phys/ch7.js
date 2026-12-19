// الفصل السابع: إلكترونيات الحالة الصلبة. Simulations: the semiconductor crystal (pure, n-type, p-type, carriers moving
// in a field), the pn junction diode (depletion layer, I–V curve, forward and reverse bias), rectification (half and full
// wave), and the transistor as an amplifier (Ic = βIb).
import { stage, canvas2d, sliders, choice, readouts, note, plot } from './ui.js';

const TAU = Math.PI * 2;

// ---------- 1. the crystal ----------
function dopeMount(box, kit) {
    const st = stage(box, 270);
    let kind = 'i', field = false;
    const TXT = { i: 'نقي: كل إلكترون حر يقابله فجوة، وعددهما قليل بدرجة حرارة الغرفة', n: 'نوع n: ذرة خماسية التكافؤ (فسفور) تعطي إلكترون زائد حر. الإلكترونات أغلبية', p: 'نوع p: ذرة ثلاثية التكافؤ (بورون) تترك فجوة. الفجوات أغلبية' };
    choice(box, [['i', 'نقي'], ['n', 'نوع n'], ['p', 'نوع p']], 'i', (k) => { kind = k; seed(); kit.tip(st.el, TXT[k]); show(); });
    choice(box, [['off', 'بدون مجال'], ['on', 'سلّط فرق جهد']], 'off', (k) => { field = k === 'on'; kit.tip(st.el, field ? 'الإلكترونات تتحرك نحو القطب الموجب، والفجوات تتحرك بعكسها' : 'حركة عشوائية بدون اتجاه'); });
    const out = readouts(box);
    const show = () => out.set([['حاملات الشحنة الأغلبية', kind === 'n' ? 'الإلكترونات' : kind === 'p' ? 'الفجوات' : 'متساوية'], ['الشائبة', kind === 'n' ? 'مانحة (P, As, Sb)' : kind === 'p' ? 'قابلة (B, Al, Ga, In)' : 'بدون'], ['الشحنة الكلية للبلورة', 'متعادلة']]);
    show();
    let carriers = [];
    const cols = 7, rows = 5;
    const seed = () => {
        carriers = [];
        const add = (t, n) => { for (let i = 0; i < n; i++) carriers.push({ t, x: Math.random(), y: Math.random(), vx: 0, vy: 0 }); };
        if (kind === 'i') { add('e', 3); add('h', 3); } else if (kind === 'n') { add('e', 12); add('h', 1); } else { add('h', 12); add('e', 1); }
    };
    seed();
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const ox = 26, oy = 26, sx = (W - 52) / (cols - 1), sy = (H - 52) / (rows - 1);
        g.strokeStyle = 'rgba(148,163,184,.35)'; g.lineWidth = 3;
        for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) { const x = ox + c * sx, y = oy + r * sy; if (c < cols - 1) { g.beginPath(); g.moveTo(x, y); g.lineTo(x + sx, y); g.stroke(); } if (r < rows - 1) { g.beginPath(); g.moveTo(x, y); g.lineTo(x, y + sy); g.stroke(); } }
        for (let r = 0; r < rows; r++) for (let c = 0; c < cols; c++) {
            const i = r * cols + c, x = ox + c * sx, y = oy + r * sy, d = kind !== 'i' && [8, 16, 26].includes(i);
            g.fillStyle = d ? (kind === 'n' ? '#F59E0B' : '#A78BFA') : '#475569'; g.beginPath(); g.arc(x, y, 13, 0, TAU); g.fill();
            g.fillStyle = '#fff'; g.font = '700 10px system-ui'; g.textAlign = 'center'; g.fillText(d ? (kind === 'n' ? 'P' : 'B') : 'Si', x, y + 4);
        }
        g.textAlign = 'start';
        carriers.forEach((p) => {
            const drift = field ? (p.t === 'e' ? -1 : 1) * 0.18 : 0;
            p.vx += (Math.random() - 0.5) * 0.6 * dt; p.vy += (Math.random() - 0.5) * 0.6 * dt; p.vx *= 0.96; p.vy *= 0.96;
            p.x += (p.vx + drift) * dt; p.y += p.vy * dt;
            if (p.x < 0) p.x += 1; if (p.x > 1) p.x -= 1; if (p.y < 0.02) p.y = 0.98; if (p.y > 0.98) p.y = 0.02;
            const x = 14 + p.x * (W - 28), y = 14 + p.y * (H - 28);
            if (p.t === 'e') { g.fillStyle = '#60A5FA'; g.beginPath(); g.arc(x, y, 5, 0, TAU); g.fill(); }
            else { g.strokeStyle = '#F8FAFC'; g.lineWidth = 2; g.beginPath(); g.arc(x, y, 5, 0, TAU); g.stroke(); }
        });
        if (field) { g.fillStyle = '#F87171'; g.font = '700 13px system-ui'; g.fillText('+', W - 14, H / 2); g.fillStyle = '#60A5FA'; g.fillText('−', 4, H / 2); }
        st.hud(['● إلكترون', '○ فجوة']);
    });
    return () => cv.stop();
}

// ---------- 2. the pn junction diode ----------
function diodeMount(box, kit) {
    const st = stage(box, 300);
    const ctl = sliders(box, [{ k: 'V', t: 'فولطية الانحياز', min: -6, max: 1, step: 0.05, v: 0.8, fmt: (x) => x.toFixed(2) + ' V' }], (v) => { kit.tip(st.el, v.V > 0.7 ? 'انحياز أمامي فوق جهد الحاجز: المنطقة الفقيرة تضيق جداً ويمر تيار كبير' : v.V > 0 ? 'انحياز أمامي لكن أقل من جهد الحاجز (0.7 V للسليكون): تيار صغير' : 'انحياز عكسي: المنطقة الفقيرة تتسع وما يمر إلا تيار تسرب صغير جداً'); show(); });
    const out = readouts(box);
    const I = (V) => (V >= 0 ? 1e-9 * (Math.exp(V / 0.026 / 1.6) - 1) : -1e-9);
    const show = () => { const V = ctl.vals.V; out.set([['نوع الانحياز', V > 0 ? 'أمامي' : V < 0 ? 'عكسي' : 'بدون'], ['التيار', kit.si(Math.min(I(V), 0.5), 'A')], ['جهد الحاجز (سليكون)', '0.7 V'], ['المنطقة الفقيرة', V > 0.6 ? 'ضيقة جداً' : V >= 0 ? 'ضيقة' : 'عريضة']]); };
    show();
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const V = ctl.vals.V, cx = W / 2, y0 = 24, h = 86, wd = Math.max(6, 22 - V * 16 + (V < 0 ? -V * 6 : 0));
        g.fillStyle = 'rgba(167,139,250,.25)'; g.fillRect(24, y0, cx - 24, h); g.fillStyle = 'rgba(245,158,11,.25)'; g.fillRect(cx, y0, W - 24 - cx, h);
        g.fillStyle = 'rgba(15,23,42,.85)'; g.fillRect(cx - wd, y0, wd * 2, h);
        g.fillStyle = '#94A3B8'; g.font = '700 12px system-ui'; g.textAlign = 'center'; g.fillText('p', 40, y0 + 16); g.fillText('n', W - 40, y0 + 16); g.font = '600 10px system-ui'; g.fillText('المنطقة الفقيرة', cx, y0 + h + 14);
        // fixed ions in the depletion layer
        for (let k = 0; k < 4; k++) { g.fillStyle = '#F87171'; g.fillText('+', cx + wd / 2, y0 + 20 + k * 20); g.fillStyle = '#60A5FA'; g.fillText('−', cx - wd / 2, y0 + 20 + k * 20); }
        const flow = V > 0.6 ? Math.min(1, (V - 0.55) * 3) : 0;
        for (let k = 0; k < 10; k++) {
            const ph = ((t * 0.5 * (0.2 + flow * 2) + k / 10) % 1);
            const hx = 30 + ph * (flow ? W - 60 : cx - wd - 40), ex = W - 30 - ph * (flow ? W - 60 : W - 24 - cx - wd - 16), yy = y0 + 12 + (k % 5) * 16;
            g.strokeStyle = '#F8FAFC'; g.lineWidth = 1.6; g.beginPath(); g.arc(hx, yy, 4, 0, TAU); g.stroke();
            g.fillStyle = '#60A5FA'; g.beginPath(); g.arc(ex, yy + 6, 4, 0, TAU); g.fill();
        }
        g.textAlign = 'start';
        // I–V curve
        const pts = []; for (let v = -6; v <= 1; v += 0.02) pts.push([v, Math.min(I(v), 0.05)]);
        const P = plot(g, 30, y0 + h + 26, W - 50, H - (y0 + h + 52), { xs: [-6, 1], ys: [-0.004, 0.05], series: [{ c: '#34D399', pts }], xl: 'V', yl: 'I' });
        g.strokeStyle = '#475569'; g.beginPath(); g.moveTo(P.X(0), y0 + h + 26); g.lineTo(P.X(0), H - 26); g.stroke();
        g.fillStyle = '#FDE68A'; g.beginPath(); g.arc(P.X(V), P.Y(Math.min(I(V), 0.05)), 5, 0, TAU); g.fill();
        st.hud([V > 0 ? 'أمامي' : 'عكسي']);
    });
    return () => cv.stop();
}

// ---------- 3. rectification ----------
function rectMount(box, kit) {
    const st = stage(box, 250);
    let mode = 'half';
    choice(box, [['half', 'نصف موجة (ثنائي واحد)'], ['full', 'موجة كاملة (قنطرة)']], 'half', (k) => { mode = k; kit.tip(st.el, k === 'half' ? 'الثنائي يمرر نصف الموجة الموجب بس' : 'أربعة ثنائيات: النصف السالب ينقلب ويصير موجب'); });
    const ctl = sliders(box, [{ k: 'Vm', t: 'الفولطية العظمى', min: 2, max: 20, step: 1, v: 10, fmt: (x) => x + ' V' }]);
    note(box, 'التقويم: تحويل التيار المتناوب إلى تيار باتجاه واحد (نابض). تضاف متسعة بعدين حتى تنعّم الموجة.');
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const Vm = ctl.vals.Vm, vin = [], vout = [];
        for (let x = 0; x <= 3; x += 0.01) { const v = Vm * Math.sin(TAU * x - t * 2); vin.push([x, v]); const o = mode === 'half' ? Math.max(0, v - 0.7) : Math.max(0, Math.abs(v) - 1.4); vout.push([x, o]); }
        plot(g, 30, 16, W - 46, (H - 50) / 2, { xs: [0, 3], ys: [-21, 21], series: [{ c: '#60A5FA', pts: vin }], xl: '', yl: 'الداخل' });
        plot(g, 30, 30 + (H - 50) / 2, W - 46, (H - 50) / 2, { xs: [0, 3], ys: [-2, 21], series: [{ c: '#34D399', pts: vout }], xl: 't', yl: 'الخارج' });
        st.hud([mode === 'half' ? 'نصف موجة' : 'موجة كاملة']);
    });
    return () => cv.stop();
}

// ---------- 4. the transistor ----------
function trMount(box, kit) {
    const st = stage(box, 260);
    const ctl = sliders(box, [
        { k: 'Ib', t: 'تيار القاعدة Ib', min: 0, max: 100, step: 5, v: 40, fmt: (x) => x + ' µA' },
        { k: 'b', t: 'معامل التكبير β', min: 20, max: 300, step: 10, v: 100, fmt: (x) => x },
    ], () => show());
    const out = readouts(box);
    const show = () => { const { Ib, b } = ctl.vals, Ic = b * Ib * 1e-6, Ie = Ic + Ib * 1e-6, a = b / (1 + b); out.set([['تيار الجامع Ic = βIb', kit.si(Ic, 'A')], ['تيار الباعث Ie = Ib + Ic', kit.si(Ie, 'A')], ['α = Ic/Ie', a.toFixed(4)], ['تكبير التيار', b + ' مرة']]); };
    show();
    note(box, 'تيار صغير بالقاعدة يتحكم بتيار كبير بالجامع. لهذا يستعمل الترانزستر مكبراً ومفتاحاً إلكترونياً.');
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const { Ib, b } = ctl.vals, Ic = b * Ib, cx = W * 0.36, cy = H / 2;
        // NPN symbol
        g.strokeStyle = '#E2E8F0'; g.lineWidth = 3; g.beginPath(); g.moveTo(cx, cy - 30); g.lineTo(cx, cy + 30); g.stroke();
        g.lineWidth = 2.5; g.beginPath(); g.moveTo(cx - 50, cy); g.lineTo(cx, cy); g.moveTo(cx, cy - 12); g.lineTo(cx + 40, cy - 46); g.lineTo(cx + 40, cy - 90); g.moveTo(cx, cy + 12); g.lineTo(cx + 40, cy + 46); g.lineTo(cx + 40, cy + 90); g.stroke();
        g.fillStyle = '#E2E8F0'; g.beginPath(); g.moveTo(cx + 40, cy + 46); g.lineTo(cx + 26, cy + 42); g.lineTo(cx + 33, cy + 32); g.fill();
        g.fillStyle = '#94A3B8'; g.font = '700 11px system-ui'; g.fillText('B', cx - 62, cy + 4); g.fillText('C', cx + 48, cy - 80); g.fillText('E', cx + 48, cy + 86);
        const dots = (path, n, speed, c, r) => { g.fillStyle = c; for (let k = 0; k < n; k++) { const p = ((t * speed + k / n) % 1); const [x, y] = path(p); g.beginPath(); g.arc(x, y, r, 0, TAU); g.fill(); } };
        if (Ib > 0) dots((p) => [cx - 50 + p * 50, cy], 3, 0.25 + Ib / 200, '#FDE68A', 2.5);
        if (Ic > 0) dots((p) => (p < 0.5 ? [cx + 40, cy - 90 + p * 2 * 44] : [cx + 40 - (p - 0.5) * 2 * 40, cy - 46 + (p - 0.5) * 2 * 34]), Math.min(14, 3 + Ic / 400), 0.3 + Math.min(1.5, Ic / 3000), '#34D399', 3);
        if (Ic > 0) dots((p) => [cx + p * 40, cy + 12 + p * 34], Math.min(14, 3 + Ic / 400), 0.3 + Math.min(1.5, Ic / 3000), '#34D399', 3);
        // bars
        const bx = W * 0.66, bw = W * 0.28;
        g.fillStyle = '#94A3B8'; g.font = '600 11px system-ui'; g.fillText('Ib', bx, 40); g.fillText('Ic', bx, 100);
        g.fillStyle = '#334155'; g.fillRect(bx, 46, bw, 12); g.fillRect(bx, 106, bw, 12);
        g.fillStyle = '#FDE68A'; g.fillRect(bx, 46, bw * Ib / 100, 12); g.fillStyle = '#34D399'; g.fillRect(bx, 106, bw * Math.min(1, Ic / 30000), 12);
        // small input wave and the amplified output
        const wv = (y0, amp, c) => { g.strokeStyle = c; g.lineWidth = 2; g.beginPath(); for (let x = 0; x <= bw; x += 2) { const y = y0 + amp * Math.sin(x / 10 - t * 3); x ? g.lineTo(bx + x, y) : g.moveTo(bx + x, y); } g.stroke(); };
        wv(160, 4, '#FDE68A'); wv(210, Math.min(26, 4 * b / 30), '#34D399');
        g.fillStyle = '#94A3B8'; g.fillText('إشارة الدخل', bx, 146); g.fillText('إشارة الخرج', bx, 186);
        st.hud(['β = Ic / Ib = ' + b]);
    });
    return () => cv.stop();
}

const fr = (a, b) => `<span class="fr"><span>${a}</span><span>${b}</span></span>`;
const laws = [
    { g: 'أشباه الموصلات', l: [
        { t: 'شبه الموصل النقي', f: 'n<sub>e</sub> = n<sub>h</sub>', s: 'عدد الإلكترونات الحرة يساوي عدد الفجوات. التوصيلية تزداد بارتفاع درجة الحرارة (عكس الفلزات)', n: 'السليكون والجرمانيوم رباعيا التكافؤ.' },
        { t: 'شبه الموصل نوع n', f: 'n<sub>e</sub> ≫ n<sub>h</sub>', s: 'الشائبة مانحة خماسية التكافؤ (P, As, Sb). الأغلبية إلكترونات، والبلورة متعادلة كهربائياً', star: 1 },
        { t: 'شبه الموصل نوع p', f: 'n<sub>h</sub> ≫ n<sub>e</sub>', s: 'الشائبة قابلة ثلاثية التكافؤ (B, Al, Ga, In). الأغلبية فجوات، والبلورة متعادلة كهربائياً', star: 1 },
    ] },
    { g: 'الثنائي البلوري (الوصلة pn)', l: [
        { t: 'جهد الحاجز', f: 'V<sub>B</sub> ≈ 0.7 V (Si) ,  0.3 V (Ge)', s: 'ينشأ عن الأيونات الموجبة والسالبة الثابتة بالمنطقة الفقيرة', star: 1 },
        { t: 'الانحياز الأمامي', f: 'p ← (+) ,  n ← (−)', s: 'المنطقة الفقيرة تضيق والمقاومة صغيرة ويمر تيار كبير (بعد تجاوز جهد الحاجز)', star: 1 },
        { t: 'الانحياز العكسي', f: 'p ← (−) ,  n ← (+)', s: 'المنطقة الفقيرة تتسع والمقاومة كبيرة جداً، ويمر تيار تسرب صغير جداً من حاملات الأقلية', star: 1 },
        { t: 'تيار الثنائي بانحياز أمامي', f: 'I = ' + fr('V − V<sub>B</sub>', 'R'), s: 'تقريباً، لثنائي مربوط مع مقاومة R', c: [['V', 'V', 5], ['VB', 'V', 0.7], ['R', 'Ω', 220]], fn: (v, b, r) => (Math.max(0, v - b) / r * 1000).toFixed(2) + ' mA' },
    ] },
    { g: 'الترانزستر', l: [
        { t: 'تيارات الترانزستر', f: 'I<sub>E</sub> = I<sub>B</sub> + I<sub>C</sub>', star: 1, c: [['Ib', 'µA', 40], ['Ic', 'mA', 4]], fn: (b, c) => (b / 1000 + c).toFixed(3) + ' mA' },
        { t: 'معامل تكبير التيار (باعث مشترك)', f: 'β = ' + fr('I<sub>C</sub>', 'I<sub>B</sub>'), star: 1, c: [['Ic', 'mA', 4], ['Ib', 'µA', 40]], fn: (c, b) => (c * 1000 / b).toFixed(1) },
        { t: 'معامل نقل التيار (قاعدة مشتركة)', f: 'α = ' + fr('I<sub>C</sub>', 'I<sub>E</sub>') + ' < 1', star: 1, c: [['Ic', 'mA', 4], ['Ie', 'mA', 4.04]], fn: (c, e) => (c / e).toFixed(4) },
        { t: 'العلاقة بين α و β', f: 'β = ' + fr('α', '1 − α') + ' ,  α = ' + fr('β', '1 + β'), star: 1, c: [['α', '', 0.99]], fn: (a) => 'β = ' + (a / (1 - a)).toFixed(1) },
        { t: 'ربح الفولطية والقدرة', f: 'A<sub>V</sub> = ' + fr('V<sub>out</sub>', 'V<sub>in</sub>') + ' ,  A<sub>P</sub> = A<sub>I</sub> × A<sub>V</sub>', c: [['β', '', 100], ['AV', '', 50]], fn: (b, v) => (b * v).toFixed(0) },
    ] },
];
const acts = [
    { t: 'نشاط: الانحياز الأمامي والعكسي للثنائي', tools: 'ثنائي بلوري، مصباح صغير، بطارية، مقاومة حماية', steps: ['اربط الطرف p للثنائي بالقطب الموجب: المصباح يضوي (انحياز أمامي).', 'اعكس الثنائي: المصباح ما يضوي (انحياز عكسي).'], res: 'الثنائي يسمح بمرور التيار باتجاه واحد تقريباً.', sim: 'diode' },
    { t: 'نشاط: تقويم التيار المتناوب', tools: 'محولة خافضة، ثنائي (أو أربعة)، مقاومة حمل، راسم إشارة، متسعة', steps: ['اعرض فولطية المصدر: موجة جيبية.', 'اربط ثنائي واحد مع الحمل: تظهر أنصاف الموجة الموجبة بس.', 'استعمل القنطرة: يصير كل نصف موجة موجب.', 'اربط متسعة على التوازي مع الحمل: الموجة تصير أنعم.'], res: 'الثنائي مقوّم: يحول التيار المتناوب لتيار باتجاه واحد.', sim: 'rect' },
    { t: 'نشاط: الترانزستر مكبراً', tools: 'ترانزستر npn، مقاومات، بطارية، أميتران', steps: ['غيّر تيار القاعدة تغييراً صغيراً وقيس تيار الجامع.', 'تيار الجامع يتغير بمقدار أكبر بكثير.'], res: 'β = Ic/Ib، تغيير صغير بتيار القاعدة يسبب تغيير كبير بتيار الجامع.', sim: 'tr' },
];
const quiz = [
    { q: 'لصناعة بلورة نوع n يضاف للسليكون عنصر:', o: ['ثلاثي التكافؤ', 'خماسي التكافؤ', 'رباعي التكافؤ'], a: 1, w: 'الذرة الخماسية تشارك بأربعة إلكترونات بالأواصر ويبقى الخامس حراً.' },
    { q: 'الحاملات الأغلبية في البلورة نوع p هي:', o: ['الإلكترونات', 'الفجوات', 'الأيونات الموجبة'], a: 1, w: 'الشائبة الثلاثية تترك فجوة بكل ذرة.' },
    { q: 'البلورة نوع n شحنتها الكلية:', o: ['سالبة', 'موجبة', 'متعادلة'], a: 2, w: 'كل ذرة شائبة متعادلة، فالبلورة كلها متعادلة رغم كثرة الإلكترونات الحرة.' },
    { q: 'في الانحياز العكسي للثنائي، المنطقة الفقيرة:', o: ['تضيق', 'تتسع', 'تختفي'], a: 1, w: 'الجهد الخارجي يسحب حاملات الأغلبية بعيداً عن الوصلة فتتسع.' },
    { q: 'ترانزستر فيه Ib = 20 µA و β = 150. تيار الجامع:', o: ['3 mA', '0.3 mA', '30 mA'], a: 0, w: 'Ic = βIb = 150 × 20×10⁻⁶ = 3×10⁻³ A.' },
    { q: 'إذا كان α = 0.98 فإن β تساوي:', o: ['49', '98', '0.98'], a: 0, w: 'β = α/(1 − α) = 0.98/0.02 = 49.' },
    { q: 'العلاقة الصحيحة بين تيارات الترانزستر:', o: ['Ib = Ie + Ic', 'Ie = Ib + Ic', 'Ic = Ib + Ie'], a: 1, w: 'تيار الباعث يتوزع بين القاعدة والجامع.' },
    { q: 'مقاومة شبه الموصل النقي بارتفاع درجة الحرارة:', o: ['تزداد', 'تقل', 'لا تتغير'], a: 1, w: 'تتكسر أواصر أكثر فيزيد عدد الإلكترونات والفجوات الحرة.' },
];

export default {
    sims: [
        { id: 'dope', t: 'البلورة والشوائب', d: 'سليكون نقي ونوع n ونوع p: الإلكترونات والفجوات.', mount: dopeMount },
        { id: 'diode', t: 'الثنائي البلوري', d: 'غيّر الانحياز وشوف المنطقة الفقيرة ومنحني التيار والفولطية.', mount: diodeMount },
        { id: 'rect', t: 'التقويم', d: 'من تيار متناوب لتيار باتجاه واحد: نصف موجة وموجة كاملة.', mount: rectMount },
        { id: 'tr', t: 'الترانزستر', d: 'تيار القاعدة الصغير يتحكم بتيار الجامع الكبير.', mount: trMount },
    ],
    laws, acts, quiz,
};
