// الفصل الثامن: الفيزياء النووية. Simulations: a nucleus in 3D (protons and neutrons, mass defect and binding energy),
// radioactive decay and the half-life, alpha / beta / gamma (penetration and bending in a magnetic field), and the fission
// chain reaction with control rods.
import { THREE, stage, scene3d, canvas2d, sliders, choice, readouts, note, plot } from './ui.js';

const TAU = Math.PI * 2, MH = 1.007825, MN = 1.008665, U = 931.5;
const NUC = {
    He: ['الهيليوم ⁴₂He', 2, 2, 4.002603], Li: ['الليثيوم ⁷₃Li', 3, 4, 7.016004], C: ['الكاربون ¹²₆C', 6, 6, 12.0], O: ['الأوكسجين ¹⁶₈O', 8, 8, 15.994915],
    Fe: ['الحديد ⁵⁶₂₆Fe', 26, 30, 55.934937], U: ['اليورانيوم ²³⁵₉₂U', 92, 143, 235.04393],
};
const be = (k) => { const [, Z, N, M] = NUC[k], dm = Z * MH + N * MN - M; return { Z, N, A: Z + N, dm, BE: dm * U, per: dm * U / (Z + N) }; };

// ---------- 1. the nucleus ----------
function nucMount(box, kit) {
    const st = stage(box, 290);
    const sc = scene3d(st, { cam: [0, 1.5, 8], min: 4, max: 16 });
    const { S } = sc;
    const grp = new THREE.Group(); S.add(grp);
    const pM = new THREE.MeshStandardMaterial({ color: 0xef4444, roughness: 0.35, metalness: 0.1 }), nM = new THREE.MeshStandardMaterial({ color: 0x94a3b8, roughness: 0.35, metalness: 0.1 }), geo = new THREE.SphereGeometry(0.3, 18, 14);
    let key = 'C';
    const build = () => {
        while (grp.children.length) grp.remove(grp.children[0]);
        const { Z, A } = be(key), R = 0.36 * Math.cbrt(A);
        const types = Array.from({ length: A }, (_, i) => i < Z); for (let i = A - 1; i > 0; i--) { const j = Math.floor(((i * 7919) % 104729) / 104729 * (i + 1)); [types[i], types[j]] = [types[j], types[i]]; }
        for (let i = 0; i < A; i++) { const r = R * Math.cbrt((i + 0.5) / A), y = 1 - 2 * (i + 0.5) / A, rr = Math.sqrt(1 - y * y), a = i * 2.39996; const m = new THREE.Mesh(geo, types[i] ? pM : nM); m.position.set(r * rr * Math.cos(a), r * y, r * rr * Math.sin(a)); grp.add(m); }
        sc.C.position.setLength(Math.max(4.5, R * 5 + 3));
    };
    choice(box, Object.keys(NUC).map((k) => [k, NUC[k][0].split(' ')[0]]), 'C', (k) => { key = k; build(); show(); });
    const out = readouts(box);
    const show = () => { const r = be(key); out.set([['العدد الذري Z (بروتونات)', String(r.Z)], ['النيوترونات N', String(r.N)], ['العدد الكتلي A = Z + N', String(r.A)], ['النقص الكتلي Δm', r.dm.toFixed(5) + ' u'], ['طاقة الربط BE = Δm × 931.5', r.BE.toFixed(1) + ' MeV'], ['طاقة الربط لكل نيوكليون', r.per.toFixed(2) + ' MeV'], ['نصف القطر R = r₀A^⅓', (1.2 * Math.cbrt(r.A)).toFixed(2) + ' fm']]); };
    build(); show();
    note(box, 'الأحمر بروتونات والرمادي نيوترونات. كتلة النواة أقل من مجموع كتل مكوناتها، والفرق (النقص الكتلي) يتحول لطاقة ربط. الحديد أكثرها استقراراً.');
    sc.loop((dt, t) => { grp.rotation.y = t * 0.35; grp.children.forEach((m, i) => { m.position.multiplyScalar(1 + Math.sin(t * 6 + i) * 0.0008); }); });
    return () => sc.stop();
}

// ---------- 2. decay and half-life ----------
function decayMount(box, kit) {
    const st = stage(box, 300);
    const ctl = sliders(box, [{ k: 'T', t: 'عمر النصف T½', min: 1, max: 10, step: 0.5, v: 3, fmt: (x) => x + ' s' }], () => reset());
    const out = readouts(box);
    const N0 = 400; let alive, t = 0, pts = [];
    const reset = () => { alive = new Uint8Array(N0).fill(1); t = 0; pts = [[0, N0]]; };
    reset();
    const btn = document.createElement('button'); btn.className = 'ph-try'; btn.textContent = 'ابدأ من جديد'; btn.onclick = reset; box.appendChild(btn);
    note(box, 'كل نواة تضمحل عشوائياً، ما نعرف متى. بس بعد كل عمر نصف يبقى تقريباً نصف العدد.');
    const cv = canvas2d(st, (g, W, H, dt) => {
        const T = ctl.vals.T, lam = Math.LN2 / T;
        if (t < 6 * T) { t += dt; for (let i = 0; i < N0; i++) if (alive[i] && Math.random() < lam * dt) alive[i] = 0; }
        let n = 0; for (let i = 0; i < N0; i++) n += alive[i];
        if (pts.length && t - pts[pts.length - 1][0] > 0.1) pts.push([t, n]);
        const cols = 20, s = Math.min(9, (W * 0.42) / cols);
        for (let i = 0; i < N0; i++) { const x = 14 + (i % cols) * s, y = 26 + Math.floor(i / cols) * s; g.fillStyle = alive[i] ? '#F59E0B' : '#334155'; g.beginPath(); g.arc(x + s / 2, y + s / 2, s * 0.38, 0, TAU); g.fill(); }
        const gx = 14 + cols * s + 22, th = []; for (let x = 0; x <= 6 * T; x += T / 10) th.push([x, N0 * Math.pow(0.5, x / T)]);
        const P = plot(g, gx, 24, W - gx - 12, H - 56, { xs: [0, 6 * T], ys: [0, N0 * 1.05], series: [{ c: 'rgba(148,163,184,.7)', pts: th, w: 1.4 }, { c: '#F59E0B', pts }], xl: 't (s)', yl: 'N' });
        g.fillStyle = '#94A3B8'; g.font = '600 9px system-ui'; g.textAlign = 'center';
        for (let k = 1; k <= 4; k++) { const x = P.X(k * T); g.strokeStyle = 'rgba(148,163,184,.3)'; g.setLineDash([2, 3]); g.beginPath(); g.moveTo(x, 24); g.lineTo(x, H - 32); g.stroke(); g.setLineDash([]); g.fillText(k + 'T½', x, 20); }
        g.textAlign = 'start';
        out.set([['الزمن', t.toFixed(1) + ' s'], ['المتبقي N', String(n)], ['المتوقع N₀(½)^(t/T½)', (N0 * Math.pow(0.5, t / T)).toFixed(0)], ['ثابت الاضمحلال λ = 0.693/T½', lam.toFixed(3) + ' s⁻¹'], ['النشاط الإشعاعي A = λN', (lam * n).toFixed(1) + ' Bq']]);
        st.hud(['N = ' + n, 't = ' + t.toFixed(1) + ' s']);
    });
    return () => cv.stop();
}

// ---------- 3. alpha, beta, gamma ----------
function radMount(box, kit) {
    const st = stage(box, 270);
    let wall = 'none', field = 'on';
    choice(box, [['none', 'بدون حاجز'], ['paper', 'ورقة'], ['al', 'ألمنيوم'], ['pb', 'رصاص']], 'none', (k) => { wall = k; kit.tip(st.el, { none: 'الأنواع الثلاثة تنطلق', paper: 'الورقة توقف ألفا', al: 'الألمنيوم يوقف ألفا وبيتا', pb: 'الرصاص السميك يوقف أغلب أشعة كاما' }[k]); });
    choice(box, [['on', 'بوجود مجال مغناطيسي'], ['off', 'بدون مجال']], 'on', (k) => { field = k; kit.tip(st.el, k === 'on' ? 'المجال داخل الشاشة: ألفا (موجبة) تنحرف لجهة وبيتا (سالبة) للجهة المعاكسة وبانحراف أكبر، وكاما ما تنحرف' : 'بدون مجال كلها تمشي مستقيمة'); });
    const out = readouts(box);
    out.set([['ألفا α', 'نواة هيليوم ⁴₂He، شحنتها +2e، أقل نفاذية وأكبر تأيين'], ['بيتا β⁻', 'إلكترون سريع، شحنته −e، نفاذية متوسطة'], ['كاما γ', 'موجة كهرومغناطيسية بدون شحنة، أكبر نفاذية']]);
    const parts = [];
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const sx = 30, sy = H / 2, wx = W * 0.62;
        if (field === 'on') { g.strokeStyle = 'rgba(148,163,184,.3)'; g.lineWidth = 1.2; for (let y = 22; y < H - 10; y += 24) for (let x = 70; x < W - 10; x += 24) { g.beginPath(); g.moveTo(x - 3, y - 3); g.lineTo(x + 3, y + 3); g.moveTo(x + 3, y - 3); g.lineTo(x - 3, y + 3); g.stroke(); } }
        g.fillStyle = '#475569'; g.fillRect(sx - 18, sy - 18, 26, 36); g.fillStyle = '#F59E0B'; g.beginPath(); g.arc(sx, sy, 6, 0, TAU); g.fill();
        if (Math.random() < 0.5) parts.push({ k: ['a', 'b', 'g'][Math.floor(Math.random() * 3)], x: sx + 8, y: sy, vx: 140, vy: 0 });
        const stop = { paper: ['a'], al: ['a', 'b'], pb: ['a', 'b', 'g'] }[wall] || [];
        if (wall !== 'none') { g.fillStyle = { paper: '#F8FAFC', al: '#CBD5E1', pb: '#64748B' }[wall]; g.fillRect(wx, 18, wall === 'paper' ? 3 : wall === 'al' ? 7 : 16, H - 36); }
        for (let i = parts.length - 1; i >= 0; i--) {
            const p = parts[i], curv = field === 'on' && p.x > 60 ? (p.k === 'a' ? -60 : p.k === 'b' ? 260 : 0) : 0;
            const sp = Math.hypot(p.vx, p.vy); p.vy += curv * dt * (p.vx / sp); p.vx -= curv * dt * (p.vy / sp) * 0.2;
            const n = Math.hypot(p.vx, p.vy); p.vx *= 140 / n; p.vy *= 140 / n;
            p.x += p.vx * dt; p.y += p.vy * dt;
            if (p.x > wx && p.x < wx + 16 && stop.includes(p.k) && !(p.k === 'g' && Math.random() < 0.02)) { parts.splice(i, 1); continue; }
            if (p.x > W || p.y < 0 || p.y > H) { parts.splice(i, 1); continue; }
            g.fillStyle = p.k === 'a' ? '#F87171' : p.k === 'b' ? '#60A5FA' : '#FDE68A'; g.beginPath(); g.arc(p.x, p.y, p.k === 'a' ? 4.5 : p.k === 'b' ? 2.6 : 2.2, 0, TAU); g.fill();
        }
        g.font = '700 12px system-ui'; g.fillStyle = '#F87171'; g.fillText('α', W - 26, field === 'on' ? 40 : sy - 10); g.fillStyle = '#60A5FA'; g.fillText('β', W - 26, field === 'on' ? H - 30 : sy + 6); g.fillStyle = '#FDE68A'; g.fillText('γ', W - 26, sy + (field === 'on' ? 4 : 22));
        st.hud(['α أحمر · β أزرق · γ أصفر']);
    });
    return () => cv.stop();
}

// ---------- 4. the chain reaction ----------
function chainMount(box, kit) {
    const st = stage(box, 280);
    const ctl = sliders(box, [{ k: 'rods', t: 'قضبان السيطرة (امتصاص النيوترونات)', min: 0, max: 90, step: 5, v: 55, fmt: (x) => x + ' %' }], (v) => { kit.tip(st.el, v.rods > 62 ? 'دون الحرج: النيوترونات تقل والتفاعل يتوقف' : v.rods > 50 ? 'حرج: التفاعل مستمر بمعدل ثابت (المفاعل النووي)' : 'فوق الحرج: التفاعل يتضاعف بسرعة (القنبلة)'); });
    const out = readouts(box);
    note(box, 'نيوترون بطيء يشطر نواة ²³⁵U لنواتين أصغر ويحرر 2 إلى 3 نيوترونات وحوالي 200 MeV. قضبان السيطرة (الكادميوم أو البورون) تمتص الزائد منها.');
    let nuc = [], neu = [], fis = 0, last = 0;
    const reset = (W, H) => {
        nuc = []; for (let i = 0; i < 70; i++) nuc.push({ x: 20 + Math.random() * (W - 40), y: 20 + Math.random() * (H - 40), on: true });
        // the first neutron is aimed at the nucleus nearest the middle
        const c = nuc.reduce((a, n) => (Math.hypot(n.x - W / 2, n.y - H / 2) < Math.hypot(a.x - W / 2, a.y - H / 2) ? n : a), nuc[0]);
        const d = Math.hypot(c.x - 10, c.y - H / 2) || 1; neu = [{ x: 10, y: H / 2, vx: (c.x - 10) / d * 90, vy: (c.y - H / 2) / d * 90, life: 6 }]; fis = 0;
    };
    let inited = false;
    const btn = document.createElement('button'); btn.className = 'ph-try'; btn.textContent = 'أطلق نيوترون من جديد'; btn.onclick = () => { inited = false; }; box.appendChild(btn);
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        if (!inited) { reset(W, H); inited = true; }
        const rods = ctl.vals.rods / 100;
        // the control rods: grey bars that come down as the slider goes up
        g.fillStyle = 'rgba(100,116,139,.55)'; for (let k = 1; k <= 4; k++) g.fillRect(W * k / 5 - 4, 0, 8, H * rods);
        for (const n of nuc) { if (!n.on) continue; g.fillStyle = '#22C55E'; g.beginPath(); g.arc(n.x, n.y, 6, 0, TAU); g.fill(); }
        for (let i = neu.length - 1; i >= 0; i--) {
            const p = neu[i]; p.x += p.vx * dt; p.y += p.vy * dt; p.life -= dt;
            if (p.x < 4 || p.x > W - 4) p.vx = -p.vx; if (p.y < 4 || p.y > H - 4) p.vy = -p.vy;   // the reflector sends them back
            if (p.life < 0 || Math.random() < rods * 1.6 * dt) { neu.splice(i, 1); continue; }   // absorbed by the rods
            const hit = nuc.find((n) => n.on && Math.hypot(n.x - p.x, n.y - p.y) < 11);
            if (hit) {
                neu.splice(i, 1); hit.on = false; fis++;
                const k = 2 + (Math.random() < 0.5 ? 1 : 0);
                for (let j = 0; j < k; j++) { const a = Math.random() * TAU; neu.push({ x: hit.x, y: hit.y, vx: Math.cos(a) * 90, vy: Math.sin(a) * 90, life: 6 }); }
                g.fillStyle = 'rgba(253,224,71,.9)'; g.beginPath(); g.arc(hit.x, hit.y, 16, 0, TAU); g.fill();
            }
        }
        g.fillStyle = '#E2E8F0'; neu.forEach((p) => { g.beginPath(); g.arc(p.x, p.y, 2.4, 0, TAU); g.fill(); });
        const left = nuc.filter((n) => n.on).length;
        if (t - last > 0.25) { last = t; out.set([['الانشطارات', String(fis)], ['النيوترونات الحرة', String(neu.length)], ['الطاقة المتحررة (≈ 200 MeV لكل انشطار)', (fis * 200) + ' MeV'], ['الحالة', neu.length === 0 ? (left ? 'توقف التفاعل' : 'خلص الوقود') : ctl.vals.rods > 62 ? 'دون الحرج' : ctl.vals.rods > 50 ? 'حرج' : 'فوق الحرج']]); }
        st.hud(['n = ' + neu.length, 'انشطار = ' + fis]);
    });
    return () => cv.stop();
}

const fr = (a, b) => `<span class="fr"><span>${a}</span><span>${b}</span></span>`;
const laws = [
    { g: 'تركيب النواة', l: [
        { t: 'العدد الكتلي', f: 'A = Z + N', s: '<b>Z</b> العدد الذري (البروتونات) · <b>N</b> النيوترونات · رمز النواة <b>ᴬ_Z X</b>', star: 1, c: [['Z', '', 92], ['N', '', 143]], fn: (z, n) => String(z + n) },
        { t: 'نصف قطر النواة', f: 'R = r<sub>0</sub> A<sup>⅓</sup>', s: '<b>r₀</b> = 1.2 fm = 1.2×10⁻¹⁵ m', c: [['A', '', 27]], fn: (a) => (1.2 * Math.cbrt(a)).toFixed(3) + ' fm' },
        { t: 'تكافؤ الكتلة والطاقة', f: 'E = m c<sup>2</sup> ,  1 u = 931.5 MeV', s: '<b>u</b> وحدة الكتل الذرية = 1.66×10⁻²⁷ kg', star: 1, c: [['m', 'u', 0.01]], fn: (m) => (m * U).toFixed(3) + ' MeV' },
    ] },
    { g: 'طاقة الربط النووية', l: [
        { t: 'النقص الكتلي', f: 'Δm = (Z m<sub>p</sub> + N m<sub>n</sub>) − M<sub>nucleus</sub>', s: '<b>m<sub>p</sub></b> = 1.007276 u · <b>m<sub>n</sub></b> = 1.008665 u (أو بالكتل الذرية: m<sub>H</sub> = 1.007825 u)', star: 1, c: [['Z', '', 2], ['N', '', 2], ['M', 'u', 4.002603]], fn: (z, n, m) => (z * MH + n * MN - m).toFixed(6) + ' u' },
        { t: 'طاقة الربط', f: 'BE = Δm × 931.5 MeV', star: 1, c: [['Δm', 'u', 0.030377]], fn: (d) => (d * U).toFixed(3) + ' MeV' },
        { t: 'معدل طاقة الربط لكل نيوكليون', f: 'BE/A', s: 'كلما زاد كانت النواة أكثر استقراراً، وأعلاه قرب الحديد (≈ 8.8 MeV)', star: 1, c: [['BE', 'MeV', 28.3], ['A', '', 4]], fn: (b, a) => (b / a).toFixed(3) + ' MeV' },
        { t: 'طاقة التفاعل النووي', f: 'Q = (Σm<sub>قبل</sub> − Σm<sub>بعد</sub>) × 931.5 MeV', s: 'موجبة: تتحرر طاقة', c: [['قبل', 'u', 236.0526], ['بعد', 'u', 235.8667]], fn: (a, b) => ((a - b) * U).toFixed(2) + ' MeV' },
    ] },
    { g: 'النشاط الإشعاعي', l: [
        { t: 'قانون الاضمحلال', f: 'N = N<sub>0</sub> e<sup>−λt</sup> = N<sub>0</sub> (½)<sup>t/T½</sup>', s: '<b>N₀</b> العدد الابتدائي · <b>λ</b> ثابت الاضمحلال (s⁻¹)', star: 1, c: [['N₀', '', 8000], ['t', 'يوم', 24], ['T½', 'يوم', 8]], fn: (n, t, h) => (n * Math.pow(0.5, t / h)).toFixed(0) },
        { t: 'عمر النصف', f: 'T<sub>½</sub> = ' + fr('ln 2', 'λ') + ' = ' + fr('0.693', 'λ'), star: 1, c: [['λ', 's⁻¹', 0.01]], fn: (l) => (Math.LN2 / l).toFixed(2) + ' s' },
        { t: 'النشاط الإشعاعي', f: 'A = λ N', s: 'وحدته البكرل (Bq) = اضمحلال/ثانية · <b>A = A₀ (½)<sup>t/T½</sup></b>', star: 1, c: [['λ', 's⁻¹', 0.01], ['N', '×10²⁰', 5]], fn: (l, n) => (l * n * 1e20).toExponential(3) + ' Bq' },
        { t: 'اضمحلال ألفا', f: '<sup>A</sup><sub>Z</sub>X → <sup>A−4</sup><sub>Z−2</sub>Y + <sup>4</sup><sub>2</sub>He', s: 'العدد الكتلي يقل 4 والذري يقل 2', star: 1, c: [['A', '', 238], ['Z', '', 92]], fn: (a, z) => 'A = ' + (a - 4) + ' · Z = ' + (z - 2) },
        { t: 'اضمحلال بيتا السالب', f: '<sup>A</sup><sub>Z</sub>X → <sup>A</sup><sub>Z+1</sub>Y + <sup>0</sup><sub>−1</sub>e + ν̄', s: 'نيوترون يتحول لبروتون: العدد الذري يزيد 1 والكتلي ما يتغير', star: 1, c: [['A', '', 14], ['Z', '', 6]], fn: (a, z) => 'A = ' + a + ' · Z = ' + (z + 1) },
        { t: 'انبعاث كاما', f: '<sup>A</sup><sub>Z</sub>X* → <sup>A</sup><sub>Z</sub>X + γ', s: 'النواة المثارة تتخلص من الطاقة الزائدة بدون تغير بـ A أو Z' },
    ] },
    { g: 'الانشطار والاندماج', l: [
        { t: 'الانشطار النووي', f: '<sup>1</sup><sub>0</sub>n + <sup>235</sup><sub>92</sub>U → <sup>141</sup><sub>56</sub>Ba + <sup>92</sup><sub>36</sub>Kr + 3 <sup>1</sup><sub>0</sub>n + Q', s: 'تتحرر ≈ 200 MeV لكل انشطار. التفاعل المتسلسل يتحكم به بقضبان السيطرة والمهدئ', star: 1 },
        { t: 'الاندماج النووي', f: '<sup>2</sup><sub>1</sub>H + <sup>3</sup><sub>1</sub>H → <sup>4</sup><sub>2</sub>He + <sup>1</sup><sub>0</sub>n + 17.6 MeV', s: 'اتحاد نوى خفيفة بدرجات حرارة عالية جداً، وهو مصدر طاقة الشمس', star: 1 },
    ] },
];
const acts = [
    { t: 'نشاط: محاكاة عمر النصف بالقطع النقدية', tools: '100 قطعة نقدية (أو نرد)', steps: ['ارمِ كل القطع، وشيل اللي تطلع "صورة" (اضمحلت).', 'عد الباقي وسجله، وكرر بالباقي.', 'ارسم العدد المتبقي مع رقم الرمية.'], res: 'بكل رمية يقل العدد للنصف تقريباً: عمر النصف رمية وحدة. الاضمحلال عشوائي للنواة الواحدة ومنتظم للعدد الكبير.', sim: 'decay' },
    { t: 'نشاط: نفاذية الإشعاعات', tools: 'مصادر مشعة (بإشراف المدرس)، عداد كايكر، ورقة، صفيحة ألمنيوم، لوح رصاص', steps: ['قيس معدل العد بدون حاجز.', 'ضع الورقة: يقل العد إذا المصدر يبعث ألفا.', 'ضع الألمنيوم ثم الرصاص وقارن.'], res: 'ألفا تتوقف بالورقة، بيتا بالألمنيوم، وكاما تحتاج رصاص سميك.', sim: 'rad' },
    { t: 'نشاط: التفاعل المتسلسل', tools: 'أحجار دومينو مرتبة بشكل شجري', steps: ['ادفع الحجر الأول: كل حجر يسقط حجرين بعده فيتسارع السقوط.', 'شيل بعض الأحجار (قضبان سيطرة): يتباطأ التفاعل أو يتوقف.'], res: 'بالمفاعل النووي نسيطر على عدد النيوترونات حتى يبقى التفاعل حرجاً ومستقراً.', sim: 'chain' },
];
const quiz = [
    { q: 'نواة ²³⁸₉₂U تبعث جسيم ألفا. العدد الكتلي والذري للنواة الناتجة:', o: ['234 و 90', '238 و 93', '234 و 92'], a: 0, w: 'ألفا = ⁴₂He، فالكتلي يقل 4 والذري يقل 2.' },
    { q: 'في اضمحلال بيتا السالب:', o: ['يقل العدد الذري بواحد', 'يزداد العدد الذري بواحد', 'يقل العدد الكتلي بواحد'], a: 1, w: 'نيوترون يتحول لبروتون وإلكترون، فـ Z يزيد 1 و A يبقى.' },
    { q: 'عنصر عمر نصفه 8 أيام. بعد 24 يوماً يبقى من كتلته:', o: ['1/3', '1/8', '1/4'], a: 1, w: '24/8 = 3 أعمار نصف، و (½)³ = 1/8.' },
    { q: 'ثابت الاضمحلال لعنصر 0.0693 s⁻¹. عمر النصف:', o: ['10 s', '0.1 s', '100 s'], a: 0, w: 'T½ = 0.693/λ = 0.693/0.0693 = 10 s.' },
    { q: 'أكثر النوى استقراراً هي اللي لها:', o: ['أكبر طاقة ربط كلية', 'أكبر معدل طاقة ربط لكل نيوكليون', 'أكبر عدد كتلي'], a: 1, w: 'المقياس BE/A، وأعلاه قرب الحديد.' },
    { q: 'نقص كتلي مقداره 0.01 u يكافئ طاقة:', o: ['9.315 MeV', '93.15 MeV', '0.9315 MeV'], a: 0, w: 'E = 0.01 × 931.5 = 9.315 MeV.' },
    { q: 'الإشعاع الذي لا ينحرف في المجال المغناطيسي:', o: ['ألفا', 'بيتا', 'كاما'], a: 2, w: 'كاما موجات كهرومغناطيسية بدون شحنة.' },
    { q: 'وظيفة قضبان السيطرة في المفاعل النووي:', o: ['تبطئة النيوترونات', 'امتصاص النيوترونات الزائدة', 'تبريد المفاعل'], a: 1, w: 'تمتص النيوترونات (كادميوم أو بورون) فتسيطر على معدل الانشطار. التبطئة وظيفة المهدئ.' },
];

export default {
    sims: [
        { id: 'nuc', t: 'النواة 3D', d: 'اختار نواة وشوف مكوناتها ونقصها الكتلي وطاقة ربطها.', mount: nucMount },
        { id: 'decay', t: 'الاضمحلال وعمر النصف', d: '400 نواة تضمحل عشوائياً، والمنحني يطابق القانون.', mount: decayMount },
        { id: 'rad', t: 'ألفا وبيتا وكاما', d: 'النفاذية خلال الحواجز والانحراف بالمجال المغناطيسي.', mount: radMount },
        { id: 'chain', t: 'التفاعل المتسلسل', d: 'انشطار اليورانيوم وقضبان السيطرة.', mount: chainMount },
    ],
    laws, acts, quiz,
};
