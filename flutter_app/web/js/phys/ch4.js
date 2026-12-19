// الفصل الرابع: الموجات الكهرومغناطيسية. Simulations: the travelling wave in 3D (E and B at right angles, both at right
// angles to the motion), the oscillating LC circuit feeding a dipole antenna, and the electromagnetic spectrum.
import { THREE, stage, scene3d, canvas2d, sliders, readouts, note } from './ui.js';

const C0 = 3e8, H = 6.63e-34, EV = 1.6e-19, TAU = Math.PI * 2;
const BANDS = [
    [1e-1, 1e5, 'موجات الراديو', '#64748B'], [1e-3, 1e-1, 'المايكروويف', '#0EA5E9'], [7e-7, 1e-3, 'تحت الحمراء', '#EF4444'],
    [4e-7, 7e-7, 'الضوء المرئي', '#22C55E'], [1e-8, 4e-7, 'فوق البنفسجية', '#8B5CF6'], [1e-11, 1e-8, 'الأشعة السينية X', '#EC4899'], [1e-15, 1e-11, 'أشعة كاما γ', '#F59E0B'],
];
const band = (l) => BANDS.find(([a, b]) => l >= a && l < b) || BANDS[0];
const visColor = (nm) => { // a wavelength in the visible band as a colour
    let r = 0, g = 0, b = 0;
    if (nm < 440) { r = (440 - nm) / 60; b = 1; } else if (nm < 490) { g = (nm - 440) / 50; b = 1; } else if (nm < 510) { g = 1; b = (510 - nm) / 20; } else if (nm < 580) { r = (nm - 510) / 70; g = 1; } else if (nm < 645) { r = 1; g = (645 - nm) / 65; } else r = 1;
    return `rgb(${Math.round(r * 255)},${Math.round(g * 255)},${Math.round(b * 255)})`;
};

// ---------- 1. the wave in 3D ----------
function waveMount(box, kit) {
    const st = stage(box, 300);
    const sc = scene3d(st, { cam: [5.5, 2.6, 5.8], target: [0, 0, 0], min: 4, max: 14 });
    const { S } = sc;
    const N = 160, Lz = 8;
    const mkLine = (c) => { const geo = new THREE.BufferGeometry(); geo.setAttribute('position', new THREE.BufferAttribute(new Float32Array(N * 3), 3)); const l = new THREE.Line(geo, new THREE.LineBasicMaterial({ color: c })); S.add(l); return geo; };
    const eLine = mkLine(0xf87171), bLine = mkLine(0x60a5fa);
    const stemsE = new THREE.LineSegments(new THREE.BufferGeometry(), new THREE.LineBasicMaterial({ color: 0xf87171, transparent: true, opacity: 0.55 }));
    const stemsB = new THREE.LineSegments(new THREE.BufferGeometry(), new THREE.LineBasicMaterial({ color: 0x60a5fa, transparent: true, opacity: 0.55 }));
    const K = 40; stemsE.geometry.setAttribute('position', new THREE.BufferAttribute(new Float32Array(K * 6), 3)); stemsB.geometry.setAttribute('position', new THREE.BufferAttribute(new Float32Array(K * 6), 3));
    S.add(stemsE, stemsB);
    const axis = new THREE.ArrowHelper(new THREE.Vector3(0, 0, 1), new THREE.Vector3(0, 0, -Lz / 2 - 0.3), Lz + 1, 0xfde68a, 0.35, 0.18); S.add(axis);
    const ctl = sliders(box, [{ k: 'lv', t: 'الطول الموجي (أُسّي)', min: -12, max: 2, step: 0.1, v: -6.3, fmt: (x) => kit.si(10 ** x, 'm') }, { k: 'amp', t: 'السعة', min: 0.4, max: 1.4, step: 0.05, v: 1, fmt: (x) => x.toFixed(2) }], () => show());
    const out = readouts(box);
    const show = () => { const l = 10 ** ctl.vals.lv, f = C0 / l, E = H * f / EV; out.set([['المنطقة', band(l)[2]], ['التردد f = c/λ', kit.si(f, 'Hz')], ['طاقة الفوتون hf', E >= 1e-3 ? kit.si(E, 'eV') : E.toExponential(2) + ' eV'], ['السرعة بالفراغ', '3×10⁸ m/s']]); };
    show();
    note(box, 'الأحمر المجال الكهربائي E والأزرق المجال المغناطيسي B: متعامدان، وبنفس الطور، وكلاهما عمودي على اتجاه الانتشار (الأصفر). لف المجسم بإصبعك.');
    kit.tip(st.el, 'كل الموجات الكهرومغناطيسية تنتقل بالفراغ بنفس السرعة c، وتختلف بالتردد والطول الموجي');
    sc.loop((dt, t) => {
        const amp = ctl.vals.amp, l = 10 ** ctl.vals.lv, b = band(l), vis = l >= 4e-7 && l < 7e-7;
        const k = TAU / 2.6, w = 3.2;
        const pe = eLine.attributes.position.array, pb = bLine.attributes.position.array;
        for (let i = 0; i < N; i++) { const z = -Lz / 2 + Lz * i / (N - 1), s = Math.sin(k * z - w * t); pe.set([0, amp * s, z], i * 3); pb.set([amp * 0.8 * s, 0, z], i * 3); }
        eLine.attributes.position.needsUpdate = true; bLine.attributes.position.needsUpdate = true;
        const se = stemsE.geometry.attributes.position.array, sb = stemsB.geometry.attributes.position.array;
        for (let i = 0; i < K; i++) { const z = -Lz / 2 + Lz * i / (K - 1), s = Math.sin(k * z - w * t); se.set([0, 0, z, 0, amp * s, z], i * 6); sb.set([0, 0, z, amp * 0.8 * s, 0, z], i * 6); }
        stemsE.geometry.attributes.position.needsUpdate = true; stemsB.geometry.attributes.position.needsUpdate = true;
        axis.setColor(new THREE.Color(vis ? visColor(l * 1e9) : b[3]));
        st.hud(['λ = ' + kit.si(l, 'm'), b[2]]);
    });
    return () => sc.stop();
}

// ---------- 2. the oscillating circuit and the antenna ----------
function lcMount(box, kit) {
    const st = stage(box, 280);
    const ctl = sliders(box, [{ k: 'L', t: 'المحث L', min: 1, max: 100, step: 1, v: 20, fmt: (x) => x + ' µH' }, { k: 'C', t: 'المتسعة C', min: 10, max: 1000, step: 10, v: 200, fmt: (x) => x + ' pF' }], () => show());
    const out = readouts(box);
    const show = () => { const f = 1 / (TAU * Math.sqrt(ctl.vals.L * 1e-6 * ctl.vals.C * 1e-12)), l = C0 / f; out.set([['تردد الاهتزاز f', kit.si(f, 'Hz')], ['الطول الموجي λ', kit.si(l, 'm')], ['طول الهوائي (نصف موجة)', kit.si(l / 2, 'm')], ['المنطقة', band(l)[2]]]); };
    show();
    note(box, 'الطاقة تتبادل بين المجال الكهربائي للمتسعة والمجال المغناطيسي للملف. الهوائي يشع الموجات بنفس تردد الدائرة.');
    const cv = canvas2d(st, (g, W, Hh, dt, t) => {
        const ph = t * 1.6, q = Math.cos(ph), i = Math.sin(ph);
        // capacitor
        const cx = 70, cy = 120;
        g.strokeStyle = '#E2E8F0'; g.lineWidth = 5; g.beginPath(); g.moveTo(cx - 24, cy - 12); g.lineTo(cx + 24, cy - 12); g.moveTo(cx - 24, cy + 12); g.lineTo(cx + 24, cy + 12); g.stroke();
        g.fillStyle = q > 0 ? 'rgba(239,68,68,' + Math.abs(q) + ')' : 'rgba(59,130,246,' + Math.abs(q) + ')'; g.fillRect(cx - 24, cy - 20, 48, 5);
        g.fillStyle = q > 0 ? 'rgba(59,130,246,' + Math.abs(q) + ')' : 'rgba(239,68,68,' + Math.abs(q) + ')'; g.fillRect(cx - 24, cy + 15, 48, 5);
        g.strokeStyle = 'rgba(253,230,138,' + Math.abs(q) * 0.9 + ')'; g.lineWidth = 1.5; for (let k = -2; k <= 2; k++) { g.beginPath(); g.moveTo(cx + k * 9, cy - 9); g.lineTo(cx + k * 9, cy + 9); g.stroke(); }
        // coil
        const lx = 170;
        g.strokeStyle = '#F59E0B'; g.lineWidth = 3; for (let k = 0; k < 6; k++) { g.beginPath(); g.ellipse(lx, cy - 34 + k * 14, 16, 6, 0, 0, TAU); g.stroke(); }
        g.strokeStyle = 'rgba(96,165,250,' + Math.abs(i) * 0.9 + ')'; g.lineWidth = 1.5; for (let k = 1; k <= 2; k++) { g.beginPath(); g.ellipse(lx, cy, 26 + k * 10, 50 + k * 8, 0, 0, TAU); g.stroke(); }
        g.strokeStyle = '#64748B'; g.lineWidth = 2; g.beginPath(); g.moveTo(cx, cy - 12); g.lineTo(cx, cy - 60); g.lineTo(lx, cy - 60); g.lineTo(lx, cy - 40); g.moveTo(cx, cy + 12); g.lineTo(cx, cy + 60); g.lineTo(lx, cy + 60); g.lineTo(lx, cy + 40); g.stroke();
        // energy bars
        const bx = 24, by = Hh - 70;
        g.fillStyle = '#94A3B8'; g.font = '600 11px system-ui'; g.fillText('طاقة المجال الكهربائي', bx, by - 6); g.fillText('طاقة المجال المغناطيسي', bx, by + 30);
        g.fillStyle = '#334155'; g.fillRect(bx, by, 150, 10); g.fillRect(bx, by + 36, 150, 10);
        g.fillStyle = '#F87171'; g.fillRect(bx, by, 150 * q * q, 10); g.fillStyle = '#60A5FA'; g.fillRect(bx, by + 36, 150 * i * i, 10);
        // antenna with spreading wavefronts
        const ax = W - 70, ay = 120;
        g.strokeStyle = '#CBD5E1'; g.lineWidth = 4; g.beginPath(); g.moveTo(ax, ay - 70); g.lineTo(ax, ay - 6); g.moveTo(ax, ay + 6); g.lineTo(ax, ay + 70); g.stroke();
        g.fillStyle = q > 0 ? '#EF4444' : '#3B82F6'; g.beginPath(); g.arc(ax, ay - 70, 5, 0, TAU); g.fill(); g.fillStyle = q > 0 ? '#3B82F6' : '#EF4444'; g.beginPath(); g.arc(ax, ay + 70, 5, 0, TAU); g.fill();
        for (let k = 0; k < 4; k++) { const r = ((t * 40 + k * 40) % 160) + 10; g.strokeStyle = 'rgba(253,230,138,' + (1 - r / 170) * 0.7 + ')'; g.lineWidth = 2; g.beginPath(); g.arc(ax, ay, r, Math.PI * 0.62, Math.PI * 1.38); g.stroke(); g.beginPath(); g.arc(ax, ay, r, -Math.PI * 0.38, Math.PI * 0.38); g.stroke(); }
        st.hud(['f = 1/(2π√LC)']);
    });
    return () => cv.stop();
}

// ---------- 3. the spectrum ----------
function specMount(box, kit) {
    const st = stage(box, 220);
    const ctl = sliders(box, [{ k: 'lv', t: 'الطول الموجي (أُسّي)', min: -14, max: 4, step: 0.05, v: -6.3, fmt: (x) => kit.si(10 ** x, 'm') }], () => show());
    const out = readouts(box);
    const USES = { 'موجات الراديو': 'البث الإذاعي والتلفزيوني والاتصالات', 'المايكروويف': 'الرادار، فرن المايكروويف، الهاتف النقال', 'تحت الحمراء': 'التصوير الحراري، أجهزة التحكم عن بعد', 'الضوء المرئي': 'الرؤية، الألياف البصرية', 'فوق البنفسجية': 'تعقيم الأدوات، تكوين فيتامين D', 'الأشعة السينية X': 'تصوير العظام والكشف الطبي', 'أشعة كاما γ': 'علاج الأورام، تعقيم الأغذية' };
    const show = () => { const l = 10 ** ctl.vals.lv, b = band(l); out.set([['المنطقة', b[2]], ['التردد', kit.si(C0 / l, 'Hz')], ['طاقة الفوتون', (H * C0 / l / EV).toPrecision(3) + ' eV'], ['استعمالاتها', USES[b[2]]]]); };
    show();
    note(box, 'كلما قصر الطول الموجي زاد التردد وزادت طاقة الفوتون. الضوء المرئي جزء صغير جداً من الطيف (400 إلى 700 nm).');
    const cv = canvas2d(st, (g, W, Hh) => {
        const x0 = 16, w = W - 32, y = 70, h = 44, lo = -14, hi = 4, X = (lv) => x0 + (hi - lv) / (hi - lo) * w;
        BANDS.forEach(([a, b, n, c]) => { const xa = X(Math.log10(b)), xb = X(Math.log10(Math.max(a, 1e-14))); g.fillStyle = c; g.globalAlpha = 0.85; g.fillRect(xa, y, xb - xa, h); g.globalAlpha = 1; });
        const v0 = X(Math.log10(7e-7)), v1 = X(Math.log10(4e-7)), gr = g.createLinearGradient(v0, 0, v1, 0); [700, 620, 580, 530, 470, 400].forEach((nm, k) => gr.addColorStop(k / 5, visColor(nm))); g.fillStyle = gr; g.fillRect(v0, y, v1 - v0, h);
        g.fillStyle = '#94A3B8'; g.font = '600 10px system-ui'; g.textAlign = 'center';
        [4, 0, -4, -8, -12].forEach((e) => { const x = X(e); g.fillRect(x, y + h, 1, 5); g.fillText('10^' + e + ' m', x, y + h + 17); });
        g.fillText('طول موجي أكبر ←', x0 + 50, y - 26); g.fillText('→ تردد وطاقة أكبر', x0 + w - 50, y - 26);
        const px = X(ctl.vals.lv), l = 10 ** ctl.vals.lv;
        g.fillStyle = '#fff'; g.beginPath(); g.moveTo(px, y - 4); g.lineTo(px - 7, y - 16); g.lineTo(px + 7, y - 16); g.fill(); g.fillRect(px - 1, y, 2, h);
        // the wave at that length, drawn to a fixed screen scale
        const yw = Hh - 46, kk = Math.max(0.05, Math.min(1.5, (ctl.vals.lv + 14) / 12));
        g.strokeStyle = l >= 4e-7 && l < 7e-7 ? visColor(l * 1e9) : band(l)[3]; g.lineWidth = 2.2; g.beginPath();
        for (let x = 16; x <= W - 16; x += 2) { const yy = yw + 18 * Math.sin((x / (8 + 60 * kk)) * TAU / 4 - performance.now() / 300); x > 16 ? g.lineTo(x, yy) : g.moveTo(x, yy); } g.stroke();
        g.textAlign = 'start';
        st.hud([band(l)[2]]);
    });
    return () => cv.stop();
}

const fr = (a, b) => `<span class="fr"><span>${a}</span><span>${b}</span></span>`;
const laws = [
    { g: 'خصائص الموجات الكهرومغناطيسية', l: [
        { t: 'سرعة الموجة', f: 'c = f λ', s: '<b>c</b> = 3×10⁸ m/s بالفراغ · <b>f</b> التردد (Hz) · <b>λ</b> الطول الموجي (m)', star: 1, c: [['f', 'MHz', 100]], fn: (f) => (C0 / (f * 1e6)).toFixed(3) + ' m' },
        { t: 'سرعة الضوء من ثوابت الفراغ', f: 'c = ' + fr('1', '√(μ<sub>0</sub> ε<sub>0</sub>)'), s: '<b>μ₀</b> = 4π×10⁻⁷ T·m/A · <b>ε₀</b> = 8.85×10⁻¹² C²/N·m²', c: [['μ₀', '×10⁻⁷', 4 * Math.PI], ['ε₀', '×10⁻¹²', 8.85]], fn: (m, e) => (1 / Math.sqrt(m * 1e-7 * e * 1e-12)).toExponential(3) + ' m/s' },
        { t: 'العلاقة بين المجالين', f: 'E = c B', s: 'المجالان متعامدان وبنفس الطور وعموديان على اتجاه الانتشار (موجة مستعرضة)', star: 1, c: [['B', 'µT', 1]], fn: (b) => (C0 * b * 1e-6).toFixed(1) + ' V/m' },
    ] },
    { g: 'التوليد والاستلام', l: [
        { t: 'تردد الدائرة المهتزة', f: 'f = ' + fr('1', '2π √(LC)'), s: 'دائرة LC تولد تيار متناوب عالي التردد يغذي الهوائي', star: 1, c: [['L', 'µH', 20], ['C', 'pF', 200]], fn: (l, c) => (1 / (TAU * Math.sqrt(l * 1e-6 * c * 1e-12)) / 1e6).toFixed(3) + ' MHz' },
        { t: 'طول الهوائي ثنائي القطب', f: 'ℓ = ' + fr('λ', '2'), s: 'أفضل إرسال واستلام لمن طول الهوائي نصف الطول الموجي', star: 1, c: [['f', 'MHz', 100]], fn: (f) => (C0 / (f * 1e6) / 2).toFixed(3) + ' m' },
        { t: 'الموجات تتولد من شحنات معجلة', f: 'شحنة تهتز ⟹ مجال E متغير ⟹ مجال B متغير ⟹ موجة', n: 'الشحنة الساكنة تولد مجال كهربائي بس، والمتحركة بسرعة ثابتة تولد مجال مغناطيسي ثابت، أما المعجلة فتشع موجة كهرومغناطيسية.' },
    ] },
];
const acts = [
    { t: 'نشاط: توليد الموجات الكهرومغناطيسية (تجربة هيرتز)', tools: 'ملف حث، فجوة شرارة بين كرتين، حلقة استلام فيها فجوة صغيرة', steps: ['شغّل ملف الحث: تقفز شرارات بفجوة المرسل.', 'قرّب حلقة الاستلام: تقفز شرارات صغيرة بفجوتها بدون أي سلك بين الاثنين.'], res: 'الشحنات المتذبذبة بالمرسل تشع موجات كهرومغناطيسية تنتقل بالفضاء وتحث تيار بالمستلم.', sim: 'lc' },
    { t: 'نشاط: الدائرة المهتزة', tools: 'متسعة، محث، مفتاح، راسم إشارة', steps: ['اشحن المتسعة وبعدين اربطها بالمحث.', 'لاحظ على راسم الإشارة موجة جيبية: الطاقة تنتقل بين المتسعة والمحث.', 'غيّر السعة أو الحث: يتغير التردد.'], res: 'f = 1/(2π√LC). بدون مقاومة يستمر الاهتزاز، وبوجودها يتخامد.', sim: 'lc' },
    { t: 'نشاط: استقطاب الموجات المايكروية', tools: 'مرسل ومستلم موجات مايكروية، شبكة أسلاك معدنية متوازية', steps: ['ضع الشبكة بين المرسل والمستلم ودوّرها.', 'بوضع معين تنعدم الإشارة تقريباً، وبعد تدويرها 90° تصير أعظم.'], res: 'الموجات الكهرومغناطيسية مستعرضة لذلك تستقطب.' },
];
const quiz = [
    { q: 'محطة إذاعية تبث بتردد 100 MHz. الطول الموجي لموجاتها:', o: ['3 m', '30 m', '0.3 m'], a: 0, w: 'λ = c/f = 3×10⁸ / 10⁸ = 3 m.' },
    { q: 'المجالان الكهربائي والمغناطيسي في الموجة الكهرومغناطيسية:', o: ['متوازيان', 'متعامدان وبنفس الطور', 'متعامدان وبينهما فرق طور 90°'], a: 1, w: 'متعامدان، وبنفس الطور، وكلاهما عمودي على اتجاه الانتشار.' },
    { q: 'أي من الآتية له أكبر تردد؟', o: ['موجات الراديو', 'الضوء المرئي', 'أشعة كاما'], a: 2, w: 'أشعة كاما أقصر طول موجي فأكبر تردد وأكبر طاقة فوتون.' },
    { q: 'تتولد الموجات الكهرومغناطيسية من:', o: ['شحنة ساكنة', 'شحنة تتحرك بسرعة ثابتة', 'شحنة معجلة'], a: 2, w: 'الشحنة المعجلة (المتذبذبة) تشع موجات كهرومغناطيسية.' },
    { q: 'لإرسال موجة طولها 6 m يكون طول الهوائي المناسب:', o: ['6 m', '3 m', '12 m'], a: 1, w: 'الهوائي ثنائي القطب طوله نصف الطول الموجي = 3 m.' },
    { q: 'إذا زادت سعة متسعة الدائرة المهتزة أربع مرات، فإن ترددها:', o: ['يتضاعف', 'يقل للنصف', 'يقل للربع'], a: 1, w: 'f ∝ 1/√C، فزيادة C أربع مرات تقلل f للنصف.' },
    { q: 'سرعة الموجات الكهرومغناطيسية في الفراغ:', o: ['تعتمد على ترددها', 'ثابتة لكل الأنواع', 'تعتمد على شدتها'], a: 1, w: 'كلها تنتقل بالفراغ بسرعة الضوء c = 3×10⁸ m/s.' },
];

export default {
    sims: [
        { id: 'wave', t: 'الموجة 3D', d: 'المجالان E و B ينتشران ويا الموجة. غيّر الطول الموجي وشوف المنطقة والتردد.', mount: waveMount },
        { id: 'lc', t: 'الدائرة المهتزة والهوائي', d: 'تبادل الطاقة بين المتسعة والملف، والهوائي يشع الموجات.', mount: lcMount },
        { id: 'spec', t: 'الطيف الكهرومغناطيسي', d: 'من موجات الراديو لأشعة كاما: التردد والطاقة والاستعمالات.', mount: specMount },
    ],
    laws, acts, quiz,
};
