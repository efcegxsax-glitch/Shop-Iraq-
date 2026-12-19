// الفصل الخامس: البصريات الفيزيائية. Simulations: Young's double slit (the waves from two slits and the fringes on the
// screen), diffraction by one slit, the diffraction grating (orders, and white light), and polarisation by two polaroids.
import { stage, canvas2d, sliders, choice, readouts, note, plot } from './ui.js';

const TAU = Math.PI * 2;
export const visColor = (nm, a = 1) => {
    let r = 0, g = 0, b = 0;
    if (nm < 440) { r = (440 - nm) / 60; b = 1; } else if (nm < 490) { g = (nm - 440) / 50; b = 1; } else if (nm < 510) { g = 1; b = (510 - nm) / 20; } else if (nm < 580) { r = (nm - 510) / 70; g = 1; } else if (nm < 645) { r = 1; g = (645 - nm) / 65; } else r = 1;
    return [r * 255, g * 255, b * 255, a];
};
const rgba = (c, a) => `rgba(${c[0] | 0},${c[1] | 0},${c[2] | 0},${a})`;

// ---------- 1. Young's double slit ----------
function youngMount(box, kit) {
    const st = stage(box, 290);
    const ctl = sliders(box, [
        { k: 'lam', t: 'الطول الموجي λ', min: 400, max: 700, step: 5, v: 550, fmt: (x) => x + ' nm' },
        { k: 'd', t: 'البعد بين الشقين d', min: 0.1, max: 1, step: 0.05, v: 0.3, fmt: (x) => x.toFixed(2) + ' mm' },
        { k: 'L', t: 'بعد الشاشة L', min: 0.5, max: 3, step: 0.1, v: 1.5, fmt: (x) => x.toFixed(1) + ' m' },
    ], (v, k) => { kit.tip(st.el, k === 'd' ? 'كلما قل البعد بين الشقين تباعدت الهدب' : k === 'L' ? 'كلما بعدت الشاشة تباعدت الهدب' : 'الطول الموجي الأكبر (الأحمر) يعطي هدب متباعدة أكثر'); show(); });
    const out = readouts(box);
    const show = () => { const { lam, d, L } = ctl.vals, dy = lam * 1e-9 * L / (d * 1e-3); out.set([['البعد بين هدبتين Δy', kit.si(dy, 'm')], ['موقع الهدبة المضيئة الأولى', kit.si(dy, 'm')], ['موقع الهدبة المظلمة الأولى', kit.si(dy / 2, 'm')], ['اللون', ctl.vals.lam + ' nm']]); };
    show();
    note(box, 'من كل شق تطلع موجات دائرية. وين ما تلتقي قمة ويا قمة يصير تداخل بنّاء (هدبة مضيئة)، ووين ما تلتقي قمة ويا قعر يصير تداخل إتلافي (مظلمة).');
    const off = document.createElement('canvas'), RW = 150, RH = 110; off.width = RW; off.height = RH; const og = off.getContext('2d'), img = og.createImageData(RW, RH);
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const { lam, d, L } = ctl.vals, col = visColor(lam);
        // waves: a coarse picture of the sum of two circular waves (lengths drawn to scale with each other)
        const kpx = TAU / (6 + (lam - 400) / 300 * 5), sep = 8 + d * 30, sy1 = RH / 2 - sep / 2, sy2 = RH / 2 + sep / 2, sx = 4;
        for (let y = 0; y < RH; y++) for (let x = 0; x < RW; x++) {
            const r1 = Math.hypot(x - sx, y - sy1), r2 = Math.hypot(x - sx, y - sy2), a = Math.cos(kpx * r1 - t * 5) + Math.cos(kpx * r2 - t * 5);
            const v = Math.max(0, a) / 2, i = (y * RW + x) * 4;
            img.data[i] = col[0] * v; img.data[i + 1] = col[1] * v; img.data[i + 2] = col[2] * v; img.data[i + 3] = 255;
        }
        og.putImageData(img, 0, 0);
        const pw = W - 90; g.imageSmoothingEnabled = true; g.drawImage(off, 14, 20, pw - 14, H - 40);
        // the barrier with two slits
        g.fillStyle = '#E2E8F0'; const by1 = 20 + (sy1 / RH) * (H - 40), by2 = 20 + (sy2 / RH) * (H - 40);
        g.fillRect(10, 20, 5, by1 - 24); g.fillRect(10, by1 + 4, 5, by2 - by1 - 8); g.fillRect(10, by2 + 4, 5, H - 20 - by2 - 4);
        // the screen: fringes from the real numbers (±3 mm around the centre)
        const sx0 = W - 66, half = 4e-3, dy = lam * 1e-9 * L / (d * 1e-3);
        for (let y = 20; y < H - 20; y++) { const Y = ((y - H / 2) / ((H - 40) / 2)) * half, I = Math.cos(Math.PI * Y / dy) ** 2; g.fillStyle = rgba(col, I); g.fillRect(sx0, y, 18, 1); }
        const pts = []; for (let y = 20; y < H - 20; y += 2) { const Y = ((y - H / 2) / ((H - 40) / 2)) * half; pts.push([y, Math.cos(Math.PI * Y / dy) ** 2]); }
        g.strokeStyle = rgba(col, 0.9); g.lineWidth = 1.6; g.beginPath(); pts.forEach(([y, I], i) => (i ? g.lineTo(sx0 + 24 + I * 34, y) : g.moveTo(sx0 + 24 + I * 34, y))); g.stroke();
        g.fillStyle = '#94A3B8'; g.font = '600 10px system-ui'; g.textAlign = 'center'; g.fillText('الشاشة', sx0 + 9, H - 6); g.fillText('الشقان', 13, H - 6); g.textAlign = 'start';
        st.hud(['Δy = λL/d = ' + kit.si(dy, 'm')]);
    });
    return () => cv.stop();
}

// ---------- 2. one slit ----------
function slitMount(box, kit) {
    const st = stage(box, 250);
    const ctl = sliders(box, [
        { k: 'lam', t: 'الطول الموجي λ', min: 400, max: 700, step: 5, v: 630, fmt: (x) => x + ' nm' },
        { k: 'w', t: 'عرض الشق w', min: 0.02, max: 0.3, step: 0.01, v: 0.08, fmt: (x) => x.toFixed(2) + ' mm' },
        { k: 'L', t: 'بعد الشاشة L', min: 0.5, max: 3, step: 0.1, v: 2, fmt: (x) => x.toFixed(1) + ' m' },
    ], (v, k) => { if (k === 'w') kit.tip(st.el, 'كلما ضاق الشق زاد الحيود واتسعت الهدبة المركزية'); show(); });
    const out = readouts(box);
    const show = () => { const { lam, w, L } = ctl.vals, s1 = lam * 1e-9 / (w * 1e-3), y1 = L * Math.tan(Math.asin(Math.min(1, s1))); out.set([['sin θ للمظلمة الأولى', s1.toFixed(4)], ['بعدها عن المركز', kit.si(y1, 'm')], ['عرض الهدبة المركزية', kit.si(2 * y1, 'm')], ['الشرط', 'w sin θ = mλ']]); };
    show();
    note(box, 'الهدبة المركزية مضيئة وعريضة (ضعف عرض البقية)، وشدة الهدب الجانبية تقل بالابتعاد عن المركز.');
    const cv = canvas2d(st, (g, W, H) => {
        const { lam, w, L } = ctl.vals, col = visColor(lam), half = 0.06, pts = [];
        const I = (Y) => { const th = Math.atan(Y / L), b = Math.PI * w * 1e-3 * Math.sin(th) / (lam * 1e-9); return b === 0 ? 1 : (Math.sin(b) / b) ** 2; };
        for (let x = 16; x < W - 16; x++) { const Y = ((x - W / 2) / ((W - 32) / 2)) * half, v = I(Y); g.fillStyle = rgba(col, Math.min(1, Math.sqrt(v) * 1.1)); g.fillRect(x, 30, 1, 60); pts.push([Y, v]); }
        plot(g, 16, 110, W - 32, H - 140, { xs: [-half, half], ys: [0, 1.05], series: [{ c: rgba(col, 1), pts }], xl: 'y', yl: 'I' });
        st.hud(['w sin θ = mλ (مظلمة)']);
    });
    return () => cv.stop();
}

// ---------- 3. the grating ----------
function gratingMount(box, kit) {
    const st = stage(box, 250);
    let white = 'mono';
    const ctl = sliders(box, [
        { k: 'N', t: 'عدد الشقوق لكل mm', min: 100, max: 800, step: 50, v: 300, fmt: (x) => x },
        { k: 'lam', t: 'الطول الموجي λ', min: 400, max: 700, step: 5, v: 589, fmt: (x) => x + ' nm' },
    ], () => show());
    choice(box, [['mono', 'ضوء أحادي اللون'], ['white', 'ضوء أبيض']], 'mono', (k) => { white = k; kit.tip(st.el, k === 'white' ? 'الضوء الأبيض يتحلل: البنفسجي ينحرف أقل والأحمر أكثر بكل مرتبة' : 'خطوط حادة ومضيئة لأن الشقوق كثيرة'); show(); });
    const out = readouts(box);
    const show = () => { const d = 1e-3 / ctl.vals.N, l = ctl.vals.lam * 1e-9, rows = [['ثابت المحزز d = 1/N', kit.si(d, 'm')]]; for (let m = 1; m <= 3; m++) { const s = m * l / d; rows.push(['زاوية المرتبة ' + m, s <= 1 ? (Math.asin(s) * 180 / Math.PI).toFixed(2) + '°' : 'ما تتكون']); } rows.push(['أعلى مرتبة', String(Math.floor(d / l))]); out.set(rows); };
    show();
    const cv = canvas2d(st, (g, W, H) => {
        const d = 1e-3 / ctl.vals.N, cx = W / 2, sy = 40, r = H - 70;
        g.fillStyle = '#E2E8F0'; g.fillRect(cx - 40, sy - 4, 80, 4); g.fillStyle = '#94A3B8'; g.font = '600 10px system-ui'; g.textAlign = 'center'; g.fillText('المحزز', cx, sy - 10);
        g.strokeStyle = '#334155'; g.lineWidth = 1; g.beginPath(); g.arc(cx, sy, r, 0.08 * Math.PI, 0.92 * Math.PI); g.stroke();
        const lams = white === 'white' ? Array.from({ length: 31 }, (_, i) => 400 + i * 10) : [ctl.vals.lam];
        lams.forEach((nm) => {
            const col = visColor(nm);
            for (let m = -3; m <= 3; m++) {
                const s = m * nm * 1e-9 / d; if (Math.abs(s) > 1) continue;
                const th = Math.asin(s), x = cx + Math.sin(th) * r, y = sy + Math.cos(th) * r;
                g.strokeStyle = rgba(col, m === 0 ? 0.25 : 0.5); g.lineWidth = white === 'white' ? 1 : 2; g.beginPath(); g.moveTo(cx, sy); g.lineTo(x, y); g.stroke();
                g.fillStyle = rgba(col, 1); g.beginPath(); g.arc(x, y, white === 'white' ? 3 : 6, 0, TAU); g.fill();
                if (white !== 'white' || nm === 550) { g.fillStyle = '#CBD5E1'; g.fillText(String(m), x, y + 18); }
            }
        });
        g.textAlign = 'start';
        st.hud(['d sin θ = mλ']);
    });
    return () => cv.stop();
}

// ---------- 4. polarisation ----------
function polMount(box, kit) {
    const st = stage(box, 230);
    const ctl = sliders(box, [{ k: 'th', t: 'زاوية المحلل θ', min: 0, max: 180, step: 1, v: 30, fmt: (x) => x + '°' }], (v) => { if (Math.abs(v.th - 90) < 2) kit.tip(st.el, 'المحور عمودي على المستقطب: الضوء ينقطع تماماً'); show(); });
    const out = readouts(box);
    const show = () => { const c2 = Math.cos(ctl.vals.th * Math.PI / 180) ** 2; out.set([['الشدة بعد المستقطب', '50% من الأصلية'], ['الشدة بعد المحلل I = I₀cos²θ', (c2 * 100).toFixed(1) + '% من I₀'], ['من الضوء الأصلي', (c2 * 50).toFixed(1) + '%']]); };
    show();
    note(box, 'الضوء الطبيعي غير مستقطب. المستقطب الأول يمرر المركبة الموازية لمحوره بس (نصف الشدة)، والثاني (المحلل) يتحكم بالباقي حسب الزاوية.');
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const cy = H / 2, x1 = W * 0.38, x2 = W * 0.66, th = ctl.vals.th * Math.PI / 180, I2 = Math.cos(th) ** 2;
        // unpolarised light: vibrations in many directions
        for (let k = 0; k < 6; k++) { const a = k * Math.PI / 6, x = 30 + (t * 40 + k * 14) % (x1 - 40); g.strokeStyle = 'rgba(253,230,138,.8)'; g.lineWidth = 2; g.beginPath(); g.moveTo(x - 12 * Math.cos(a), cy - 12 * Math.sin(a)); g.lineTo(x + 12 * Math.cos(a), cy + 12 * Math.sin(a)); g.stroke(); }
        g.fillStyle = 'rgba(253,230,138,.12)'; g.fillRect(16, cy - 30, x1 - 16, 60);
        g.fillStyle = 'rgba(253,230,138,.5)'; g.fillRect(x1, cy - 22, x2 - x1, 44); g.fillStyle = 'rgba(253,230,138,' + 0.5 * I2 + ')'; g.fillRect(x2, cy - 22, W - x2 - 14, 44);
        // vertical vibration between the two
        for (let k = 0; k < 3; k++) { const x = x1 + 16 + (t * 40 + k * 26) % (x2 - x1 - 26); g.strokeStyle = '#FDE68A'; g.beginPath(); g.moveTo(x, cy - 14); g.lineTo(x, cy + 14); g.stroke(); }
        // the discs are seen at a slant: an axis at angle a (from vertical) shows as (16 sin a, 46 cos a)
        const ax = (a, k) => [16 * Math.sin(a) * k, 46 * Math.cos(a) * k];
        for (let k = 0; k < 3; k++) { const x = x2 + 16 + (t * 40 + k * 26) % Math.max(10, W - x2 - 40), [dx, dy] = ax(th, 0.3 * Math.abs(Math.cos(th))); g.strokeStyle = 'rgba(253,230,138,' + (0.2 + 0.8 * I2) + ')'; g.beginPath(); g.moveTo(x - dx, cy - dy); g.lineTo(x + dx, cy + dy); g.stroke(); }
        const disc = (x, a, lab) => { const [dx, dy] = ax(a, 0.86); g.fillStyle = 'rgba(148,163,184,.25)'; g.strokeStyle = '#CBD5E1'; g.lineWidth = 2; g.beginPath(); g.ellipse(x, cy, 16, 56, 0, 0, TAU); g.fill(); g.stroke(); g.strokeStyle = '#F8FAFC'; g.lineWidth = 3; g.beginPath(); g.moveTo(x - dx, cy - dy); g.lineTo(x + dx, cy + dy); g.stroke(); g.fillStyle = '#94A3B8'; g.font = '600 11px system-ui'; g.textAlign = 'center'; g.fillText(lab, x, cy + 76); g.textAlign = 'start'; };
        disc(x1, 0, 'المستقطب'); disc(x2, th, 'المحلل');
        st.hud(['I = I₀ cos²θ = ' + (I2 * 100).toFixed(0) + '%']);
    });
    return () => cv.stop();
}

const fr = (a, b) => `<span class="fr"><span>${a}</span><span>${b}</span></span>`;
const laws = [
    { g: 'التداخل', l: [
        { t: 'شرط التداخل البنّاء (هدبة مضيئة)', f: 'ΔL = m λ', s: '<b>ΔL</b> فرق المسار البصري · <b>m</b> = 0, 1, 2, ...', star: 1, c: [['m', '', 2], ['λ', 'nm', 600]], fn: (m, l) => (m * l).toFixed(0) + ' nm' },
        { t: 'شرط التداخل الإتلافي (هدبة مظلمة)', f: 'ΔL = (m + ½) λ', star: 1, c: [['m', '', 1], ['λ', 'nm', 600]], fn: (m, l) => ((m + 0.5) * l).toFixed(0) + ' nm' },
        { t: 'تجربة يونك: البعد بين هدبتين متتاليتين', f: 'Δy = ' + fr('λ L', 'd'), s: '<b>L</b> بعد الشاشة عن الشقين · <b>d</b> البعد بين الشقين', star: 1, c: [['λ', 'nm', 600], ['L', 'm', 1.5], ['d', 'mm', 0.3]], fn: (l, L, d) => (l * 1e-9 * L / (d * 1e-3) * 1000).toFixed(3) + ' mm' },
        { t: 'موقع الهدبة المضيئة رقم m', f: 'y<sub>m</sub> = ' + fr('m λ L', 'd') + ' ,  d sin θ = m λ', c: [['m', '', 3], ['λ', 'nm', 600], ['L', 'm', 1.5], ['d', 'mm', 0.3]], fn: (m, l, L, d) => (m * l * 1e-9 * L / (d * 1e-3) * 1000).toFixed(3) + ' mm' },
        { t: 'التداخل في الأغشية الرقيقة (ضوء منعكس)', f: '2 n t = (m + ½) λ  مضيئة ,  2 n t = m λ  مظلمة', s: '<b>n</b> معامل انكسار الغشاء · <b>t</b> سمكه. نصف طول موجي إضافي بسبب الانقلاب بالطور عند الانعكاس من وسط أكثف', c: [['n', '', 1.33], ['t', 'nm', 300], ['m', '', 1]], fn: (n, t, m) => 'λ مضيئة = ' + (2 * n * t / (m + 0.5)).toFixed(0) + ' nm' },
    ] },
    { g: 'الحيود', l: [
        { t: 'الحيود من شق مفرد (الهدب المظلمة)', f: 'w sin θ = m λ', s: '<b>w</b> عرض الشق · <b>m</b> = 1, 2, 3, ... · الهدبة المركزية عرضها ضعف بقية الهدب', star: 1, c: [['m', '', 1], ['λ', 'nm', 600], ['w', 'mm', 0.1]], fn: (m, l, w) => { const s = m * l * 1e-9 / (w * 1e-3); return s > 1 ? 'ما تتكون' : (Math.asin(s) * 180 / Math.PI).toFixed(3) + '°'; } },
        { t: 'محزز الحيود', f: 'd sin θ = m λ ,  d = ' + fr('1', 'N'), s: '<b>d</b> ثابت المحزز · <b>N</b> عدد الشقوق لوحدة الطول', star: 1, c: [['N', '/mm', 300], ['m', '', 1], ['λ', 'nm', 589]], fn: (n, m, l) => { const s = m * l * 1e-9 * n * 1e3; return s > 1 ? 'ما تتكون' : (Math.asin(s) * 180 / Math.PI).toFixed(2) + '°'; } },
        { t: 'أعلى مرتبة بالمحزز', f: 'm<sub>max</sub> < ' + fr('d', 'λ'), s: 'لأن sin θ لا يتجاوز 1', c: [['N', '/mm', 300], ['λ', 'nm', 589]], fn: (n, l) => String(Math.floor(1 / (n * 1e3) / (l * 1e-9))) },
    ] },
    { g: 'الاستقطاب', l: [
        { t: 'الاستقطاب بالانعكاس (زاوية بروستر)', f: 'tan θ<sub>p</sub> = n', s: 'عندها يكون الضوء المنعكس مستقطباً كلياً، والشعاعان المنعكس والمنكسر متعامدان', star: 1, c: [['n', '', 1.5]], fn: (n) => (Math.atan(n) * 180 / Math.PI).toFixed(2) + '°' },
        { t: 'قانون مالوس (للاطلاع)', f: 'I = I<sub>0</sub> cos<sup>2</sup> θ', s: '<b>θ</b> الزاوية بين محوري المستقطب والمحلل', c: [['I₀', '%', 100], ['θ', '°', 60]], fn: (i, t) => (i * Math.cos(t * Math.PI / 180) ** 2).toFixed(2) + ' %' },
    ] },
];
const acts = [
    { t: 'نشاط: تجربة يونك ذات الشقين', tools: 'مصدر ضوء أحادي اللون (ليزر)، حاجز فيه شقان ضيقان متقاربان، شاشة', steps: ['سلّط الضوء على الشقين: تظهر على الشاشة هدب مضيئة ومظلمة متعاقبة ومتساوية البعد.', 'قرّب الشقين من بعض: الهدب تتباعد.', 'بعّد الشاشة: الهدب تتباعد. استعمل ضوء أحمر بدل الأخضر: تتباعد.'], res: 'الضوء له طبيعة موجية، و Δy = λL/d.', sim: 'young' },
    { t: 'نشاط: ألوان الأغشية الرقيقة', tools: 'محلول صابون، حلقة سلكية، مصدر ضوء أبيض', steps: ['اغمس الحلقة بالمحلول وارفعها عمودياً.', 'لاحظ أشرطة ملونة أفقية تتحرك للأسفل مع ترقق الغشاء.', 'قبل ما ينفجر الغشاء تصير قمته مظلمة.'], res: 'الضوء المنعكس من وجهي الغشاء يتداخل، والسمك يحدد أي لون يتداخل بنائياً.' },
    { t: 'نشاط: الحيود من شق مفرد', tools: 'ليزر، شق ضيق قابل للتغيير، شاشة', steps: ['سلّط الضوء على الشق: هدبة مركزية عريضة مضيئة وحولها هدب أضعف.', 'ضيّق الشق: الهدبة المركزية تتسع.'], res: 'w sin θ = mλ للهدب المظلمة، وكلما ضاق الشق زاد الحيود.', sim: 'slit' },
    { t: 'نشاط: محزز الحيود', tools: 'محزز حيود، ضوء أبيض وضوء أحادي اللون، شاشة', steps: ['بالضوء الأحادي: خطوط مضيئة حادة على أبعاد محددة.', 'بالضوء الأبيض: كل مرتبة تتحلل لطيف من البنفسجي للأحمر.'], res: 'd sin θ = mλ، والأحمر ينحرف أكثر من البنفسجي.', sim: 'grating' },
    { t: 'نشاط: الاستقطاب بالامتصاص الانتقائي', tools: 'لوحان مستقطبان (بولارويد)، مصدر ضوء', steps: ['انظر للضوء من خلال لوح واحد ودوّره: الشدة ما تتغير.', 'ضع اللوح الثاني ودوّره: الشدة تقل وتنعدم لمن يصير المحوران متعامدين.'], res: 'الضوء موجة مستعرضة. المستقطب يمرر الاهتزازات الموازية لمحوره بس.', sim: 'pol' },
];
const quiz = [
    { q: 'في تجربة يونك، إذا قلّ البعد بين الشقين إلى النصف فإن البعد بين الهدب:', o: ['يقل للنصف', 'يتضاعف', 'يبقى ثابتاً'], a: 1, w: 'Δy = λL/d يتناسب عكسياً مع d.' },
    { q: 'شرط تكوّن هدبة مظلمة في تجربة يونك أن يكون فرق المسار:', o: ['mλ', '(m + ½)λ', '2mλ'], a: 1, w: 'التداخل الإتلافي يحصل لمن الموجتان تلتقيان بفرق طور نصف دورة.' },
    { q: 'λ = 600 nm و d = 0.3 mm و L = 1.5 m. البعد بين هدبتين متتاليتين:', o: ['3 mm', '0.3 mm', '30 mm'], a: 0, w: 'Δy = 600×10⁻⁹ × 1.5 / 0.3×10⁻³ = 3×10⁻³ m = 3 mm.' },
    { q: 'في الحيود من شق مفرد، تضييق الشق يجعل الهدبة المركزية:', o: ['أضيق', 'أعرض', 'بنفس العرض'], a: 1, w: 'sin θ = λ/w للمظلمة الأولى، فكلما قل w كبرت الزاوية.' },
    { q: 'محزز فيه 500 شق لكل mm. ثابت المحزز:', o: ['2 µm', '500 µm', '0.5 µm'], a: 0, w: 'd = 1/N = 1/(500×10³) = 2×10⁻⁶ m.' },
    { q: 'ظاهرة الاستقطاب تثبت أن الضوء:', o: ['موجة طولية', 'موجة مستعرضة', 'جسيمات'], a: 1, w: 'الموجات الطولية ما تستقطب، والضوء يستقطب فهو مستعرض.' },
    { q: 'زاوية بروستر لسطح زجاج معامل انكساره √3:', o: ['30°', '60°', '45°'], a: 1, w: 'tan θp = √3 فـ θp = 60°.' },
    { q: 'في محزز الحيود والضوء الأبيض، اللون الأكثر انحرافاً في المرتبة الأولى:', o: ['البنفسجي', 'الأحمر', 'الأخضر'], a: 1, w: 'sin θ = mλ/d، الأحمر أطول طول موجي فأكبر زاوية.' },
];

export default {
    sims: [
        { id: 'young', t: 'تجربة يونك', d: 'موجتان من شقين تتداخلان: غيّر اللون والبعد بين الشقين وبعد الشاشة.', mount: youngMount },
        { id: 'slit', t: 'الحيود من شق مفرد', d: 'عرض الشق يتحكم بعرض الهدبة المركزية.', mount: slitMount },
        { id: 'grating', t: 'محزز الحيود', d: 'المراتب وزواياها، وتحلل الضوء الأبيض.', mount: gratingMount },
        { id: 'pol', t: 'الاستقطاب', d: 'مستقطب ومحلل: دوّر المحلل وشوف الشدة.', mount: polMount },
    ],
    laws, acts, quiz,
};
