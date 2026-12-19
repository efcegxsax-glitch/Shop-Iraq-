// الفصل الثاني: الحث الكهرومغناطيسي. Simulations: Faraday's magnet and coil (Lenz), a rod sliding on rails in a field
// (motional emf and the opposing force), the AC generator in 3D with its sine curve, and the transformer.
import { THREE, stage, scene3d, canvas2d, sliders, choice, readouts, note, plot } from './ui.js';

// ---------- 1. Faraday: a magnet and a coil ----------
function faradayMount(box, kit) {
    const st = stage(box, 280);
    let pole = 'N', mx = 20, drag = false, lastX = 0, prevF = 0, needle = 0, phase = 0, auto = true, said = false, emf = 0, flux = 0;
    const ctl = sliders(box, [{ k: 'N', t: 'عدد اللفات N', min: 5, max: 40, step: 1, v: 20, fmt: (x) => x }]);
    choice(box, [['N', 'القطب الشمالي N مقابل الملف'], ['S', 'القطب الجنوبي S مقابل الملف']], 'N', (k) => { pole = k; });
    const out = readouts(box);
    note(box, 'اسحب المغناطيس بإصبعك داخل الملف وطلعه. جرّب تحركه بسرعة وببطء، وجرّب توقفه داخل الملف.');
    setTimeout(() => { auto = false; }, 2800);
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const coilX = W * 0.58, coilW = Math.min(130, W * 0.34), cy = H * 0.58, mW = 104, mH = 32;
        if (auto) mx = 20 + (Math.sin(t * 2 - 1.5) * 0.5 + 0.5) * (coilX - mW + 40);
        const inside = Math.max(0, Math.min(1, (mx + mW - (coilX - 30)) / (coilW + 30)));
        flux = (pole === 'N' ? 1 : -1) * Math.sin(inside * Math.PI / 2);
        emf = -ctl.vals.N * (flux - prevF) / Math.max(dt, 0.001) / 40; prevF = flux;
        needle += (Math.max(-1, Math.min(1, emf / 6)) - needle) * 0.25;
        if (!said && !auto && Math.abs(needle) > 0.45) { said = true; kit.tip(st.el, 'التيار يتولد بس لمن يتغير الفيض. وقّف المغناطيس داخل الملف ويصير صفر'); }
        // field lines
        for (let k = 0; k < 3; k++) { g.strokeStyle = 'rgba(253,230,138,' + (0.28 - k * 0.07) + ')'; g.lineWidth = 1; g.beginPath(); g.ellipse(mx + mW / 2, cy, mW / 2 + 36 + k * 18, 16 + k * 22, 0, 0, Math.PI * 2); g.stroke(); }
        const turns = Math.round(ctl.vals.N / 2.2) + 4;
        for (let i = 0; i < turns; i++) { const x = coilX + (i + 0.5) * coilW / turns; g.strokeStyle = '#92400E'; g.lineWidth = 3; g.beginPath(); g.ellipse(x, cy, 7, 42, 0, Math.PI / 2, Math.PI * 1.5); g.stroke(); }
        const front = pole === 'N';
        g.fillStyle = front ? '#3B82F6' : '#EF4444'; g.beginPath(); g.roundRect(mx, cy - mH / 2, mW / 2, mH, [8, 0, 0, 8]); g.fill();
        g.fillStyle = front ? '#EF4444' : '#3B82F6'; g.beginPath(); g.roundRect(mx + mW / 2, cy - mH / 2, mW / 2, mH, [0, 8, 8, 0]); g.fill();
        g.fillStyle = '#fff'; g.font = '700 15px system-ui'; g.textAlign = 'center'; g.textBaseline = 'middle';
        g.fillText(front ? 'S' : 'N', mx + mW / 4, cy + 1); g.fillText(front ? 'N' : 'S', mx + mW * 0.75, cy + 1); g.textBaseline = 'alphabetic';
        phase += emf * dt * 2;
        for (let i = 0; i < turns; i++) {
            const x = coilX + (i + 0.5) * coilW / turns; g.strokeStyle = '#F59E0B'; g.lineWidth = 3; g.beginPath(); g.ellipse(x, cy, 7, 42, 0, -Math.PI / 2, Math.PI / 2); g.stroke();
            if (Math.abs(emf) > 0.3) { const a = (((phase * 3 + i * 0.5) % 1) + 1) % 1; g.fillStyle = '#FDE68A'; g.beginPath(); g.arc(x + Math.cos(a * 6.283) * 7, cy + Math.sin(a * 6.283) * 42 * (emf > 0 ? 1 : -1), 2.5, 0, 7); g.fill(); }
        }
        const gx = coilX + coilW / 2, gy = 66;
        g.strokeStyle = '#64748B'; g.lineWidth = 2; g.beginPath(); g.moveTo(coilX + 4, cy - 42); g.lineTo(coilX + 4, gy); g.lineTo(gx - 30, gy); g.moveTo(coilX + coilW - 4, cy - 42); g.lineTo(coilX + coilW - 4, gy); g.lineTo(gx + 30, gy); g.stroke();
        g.fillStyle = '#F8FAFC'; g.beginPath(); g.arc(gx, gy, 32, Math.PI, 0); g.fill();
        g.fillStyle = '#0F172A'; g.font = '700 11px system-ui'; g.fillText('G', gx, gy - 8);
        g.strokeStyle = '#0F172A'; g.lineWidth = 1; for (let k = -4; k <= 4; k++) { const a = -Math.PI / 2 + k * 0.3; g.beginPath(); g.moveTo(gx + Math.cos(a) * 26, gy + Math.sin(a) * 26); g.lineTo(gx + Math.cos(a) * 31, gy + Math.sin(a) * 31); g.stroke(); }
        const na = -Math.PI / 2 + needle * 1.2; g.strokeStyle = '#DC2626'; g.lineWidth = 2.5; g.beginPath(); g.moveTo(gx, gy); g.lineTo(gx + Math.cos(na) * 26, gy + Math.sin(na) * 26); g.stroke();
        const e = Math.abs(emf) < 0.05 ? 0 : emf;
        st.hud(['Φ = ' + flux.toFixed(2) + ' mWb', 'ε = ' + e.toFixed(2) + ' V']);
        out.set([['الفيض داخل الملف', flux.toFixed(2) + ' mWb'], ['القوة الدافعة المحتثة', e.toFixed(2) + ' V'], ['الفيض يتغير؟', Math.abs(e) < 0.05 ? 'لا، فما أكو تيار' : 'نعم، فيتولد تيار'], ['اتجاه المؤشر', e > 0.05 ? 'يمين' : e < -0.05 ? 'يسار' : 'صفر']]);
    });
    const pos = (e) => e.clientX - cv.cv.getBoundingClientRect().left;
    cv.cv.style.touchAction = 'none';
    cv.cv.onpointerdown = (e) => { const x = pos(e); if (x > mx - 14 && x < mx + 118) { drag = true; auto = false; lastX = x; cv.cv.setPointerCapture(e.pointerId); } };
    cv.cv.onpointermove = (e) => { if (!drag) return; const x = pos(e), [W] = cv.size(); mx = Math.max(-20, Math.min(W - 84, mx + x - lastX)); lastX = x; };
    cv.cv.onpointerup = () => { drag = false; };
    return () => cv.stop();
}

// ---------- 2. a rod sliding on rails: ε = vBL ----------
function rodMount(box, kit) {
    const st = stage(box, 260);
    let x = 0.2, v = 0;
    const ctl = sliders(box, [
        { k: 'v', t: 'السرعة v', min: -6, max: 6, step: 0.5, v: 3, fmt: (a) => a + ' m/s' },
        { k: 'B', t: 'المجال B', min: 0.1, max: 1, step: 0.05, v: 0.5, fmt: (a) => a.toFixed(2) + ' T' },
        { k: 'L', t: 'طول الساق L', min: 0.2, max: 1, step: 0.05, v: 0.5, fmt: (a) => a.toFixed(2) + ' m' },
        { k: 'R', t: 'المقاومة R', min: 1, max: 20, step: 1, v: 5, fmt: (a) => a + ' Ω' },
    ], (vals, k) => { if (k === 'v') kit.tip(st.el, 'المجال داخل الشاشة (×). قانون لنز: القوة المغناطيسية على الساق تعاكس حركتها دائماً'); });
    const out = readouts(box);
    note(box, 'الساق تنزلق على سكتين موصلتين داخل مجال منتظم. غيّر السرعة واتجاهها وشوف التيار والقوة المعاكسة.');
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const { v: sp, B, L, R } = ctl.vals, e = sp * B * L, I = e / R, F = B * I * L;
        v = sp; x += v * dt * 0.08; if (x > 0.95) x = 0.15; if (x < 0.1) x = 0.9;
        const top = 46, bot = H - 40, left = 40, right = W - 18;
        // field crosses
        g.strokeStyle = 'rgba(148,163,184,' + (0.2 + 0.5 * B) + ')'; g.lineWidth = 1.5;
        for (let yy = top + 14; yy < bot; yy += 26) for (let xx = left + 14; xx < right; xx += 26) { g.beginPath(); g.moveTo(xx - 4, yy - 4); g.lineTo(xx + 4, yy + 4); g.moveTo(xx + 4, yy - 4); g.lineTo(xx - 4, yy + 4); g.stroke(); }
        // rails and resistor
        const railH = (bot - top) * (0.45 + 0.55 * L), y1 = (top + bot) / 2 - railH / 2, y2 = (top + bot) / 2 + railH / 2;
        g.strokeStyle = '#CBD5E1'; g.lineWidth = 4; g.beginPath(); g.moveTo(left, y1); g.lineTo(right, y1); g.moveTo(left, y2); g.lineTo(right, y2); g.stroke();
        g.lineWidth = 2.5; g.strokeStyle = '#E2E8F0'; g.beginPath(); g.moveTo(left, y1); for (let i = 0; i <= 8; i++) g.lineTo(left + (i % 2 ? 8 : -8) * (i && i < 8 ? 1 : 0), y1 + i * (y2 - y1) / 8); g.stroke();
        g.fillStyle = '#94A3B8'; g.font = '600 11px system-ui'; g.textAlign = 'center'; g.fillText('R', left - 20, (y1 + y2) / 2 + 4);
        // the rod
        const rx = left + x * (right - left);
        g.strokeStyle = '#F59E0B'; g.lineWidth = 7; g.lineCap = 'round'; g.beginPath(); g.moveTo(rx, y1 - 6); g.lineTo(rx, y2 + 6); g.stroke(); g.lineCap = 'butt';
        // velocity arrow
        const arrow = (x0, y0, dx, dy, c, lab) => { if (Math.abs(dx) + Math.abs(dy) < 3) return; g.strokeStyle = c; g.fillStyle = c; g.lineWidth = 2.5; g.beginPath(); g.moveTo(x0, y0); g.lineTo(x0 + dx, y0 + dy); g.stroke(); const a = Math.atan2(dy, dx); g.beginPath(); g.moveTo(x0 + dx, y0 + dy); g.lineTo(x0 + dx - 9 * Math.cos(a - 0.4), y0 + dy - 9 * Math.sin(a - 0.4)); g.lineTo(x0 + dx - 9 * Math.cos(a + 0.4), y0 + dy - 9 * Math.sin(a + 0.4)); g.fill(); g.font = '700 11px system-ui'; g.fillText(lab, x0 + dx + Math.sign(dx || 1) * 12, y0 + dy - 6); };
        arrow(rx, top - 14, sp * 9, 0, '#34D399', 'v');
        arrow(rx, bot + 18, -Math.sign(sp) * Math.min(60, 8 + Math.abs(F) * 120), 0, '#F87171', 'F');
        // current: around the loop (rod, rails, resistor)
        if (Math.abs(I) > 0.001) {
            g.fillStyle = '#FDE68A';
            const per = 2 * (rx - left) + 2 * (y2 - y1), n = 12, sgn = sp > 0 ? 1 : -1;
            for (let i = 0; i < n; i++) {
                let p = (((t * 60 * Math.min(3, Math.abs(I) * 3 + 0.4) * sgn + i * per / n) % per) + per) % per, px, py;
                if (p < y2 - y1) { px = rx; py = y2 - p; } else if ((p -= y2 - y1) < rx - left) { px = rx - p; py = y1; } else if ((p -= rx - left) < y2 - y1) { px = left; py = y1 + p; } else { p -= y2 - y1; px = left + p; py = y2; }
                g.beginPath(); g.arc(px, py, 2.6, 0, 7); g.fill();
            }
        }
        st.hud(['ε = ' + e.toFixed(2) + ' V', 'I = ' + kit.si(I, 'A'), 'F = ' + kit.si(F, 'N')]);
        out.set([['القوة الدافعة ε = vBL', e.toFixed(3) + ' V'], ['التيار I = ε/R', kit.si(I, 'A')], ['القوة المعاكسة F = BIL', kit.si(F, 'N')], ['القدرة P = I²R', kit.si(I * I * R, 'W')]]);
    });
    return () => cv.stop();
}

// ---------- 3. the AC generator (3D) ----------
function genMount(box, kit) {
    const st = stage(box, 300);
    const sc = scene3d(st, { cam: [3.6, 2.4, 6.4], min: 4.5, max: 12 });
    const { S } = sc;
    const pole = (c, x, lab) => { const m = new THREE.Mesh(new THREE.BoxGeometry(1.1, 1.6, 1.4), new THREE.MeshStandardMaterial({ color: c, roughness: 0.4, metalness: 0.2 })); m.position.x = x; S.add(m); return m; };
    pole(0xef4444, -2.35); pole(0x3b82f6, 2.35);
    // field lines from N to S
    const fl = new THREE.Group(); S.add(fl);
    for (let i = 0; i < 9; i++) { const y = ((i % 3) - 1) * 0.45, z = (Math.floor(i / 3) - 1) * 0.45; const geo = new THREE.BufferGeometry().setFromPoints([new THREE.Vector3(-1.8, y, z), new THREE.Vector3(1.8, y, z)]); fl.add(new THREE.Line(geo, new THREE.LineBasicMaterial({ color: 0xfde68a, transparent: true, opacity: 0.45 }))); }
    // the coil: a rectangle of copper tube that turns about the x... axis along z (the shaft)
    const coil = new THREE.Group(); S.add(coil);
    const cu = new THREE.MeshStandardMaterial({ color: 0xd97706, metalness: 0.8, roughness: 0.3, emissive: 0x000000 });
    const W2 = 1.3, H2 = 1.0;
    const bar = (len, horiz) => { const m = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.06, len, 12), cu); if (horiz) m.rotation.z = Math.PI / 2; return m; };
    const a = bar(2 * H2, false); a.position.x = -W2; const b = bar(2 * H2, false); b.position.x = W2;
    const c = bar(2 * W2, true); c.position.y = H2; const d = bar(2 * W2, true); d.position.y = -H2;
    coil.add(a, b, c, d);
    // the shaft is the turning axis (vertical), with the two slip rings above the coil
    const shaft = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.05, 3.4, 10), new THREE.MeshStandardMaterial({ color: 0x94a3b8, metalness: 0.7, roughness: 0.3 }));
    shaft.position.y = 0.5; S.add(shaft);
    const ring1 = new THREE.Mesh(new THREE.TorusGeometry(0.16, 0.04, 10, 28), new THREE.MeshStandardMaterial({ color: 0xfbbf24, metalness: 0.9, roughness: 0.2 })); ring1.rotation.x = Math.PI / 2; ring1.position.y = 1.45;
    const ring2 = ring1.clone(); ring2.position.y = 1.75; coil.add(ring1, ring2);
    // the coil turns about the vertical axis (y): the field (x) crosses it fully when its face points along x
    const ctl = sliders(box, [
        { k: 'f', t: 'التردد f', min: 0.1, max: 1.5, step: 0.05, v: 0.4, fmt: (x) => x.toFixed(2) + ' Hz' },
        { k: 'N', t: 'عدد اللفات N', min: 10, max: 200, step: 10, v: 100, fmt: (x) => x },
        { k: 'B', t: 'المجال B', min: 0.1, max: 1, step: 0.05, v: 0.4, fmt: (x) => x.toFixed(2) + ' T' },
    ]);
    const out = readouts(box);
    note(box, 'الملف يدور بين القطبين. القوة الدافعة أعظم ما يكون لمن مستوى الملف موازي للمجال، وصفر لمن يكون عمودي عليه.');
    const A = 0.02; // m² (the coil in the book's problems: 200 cm²)
    // the curve in the corner
    const gcv = document.createElement('canvas'); gcv.className = 'ph-inset'; st.el.appendChild(gcv);
    const gg = gcv.getContext('2d'), dpr = Math.min(2, window.devicePixelRatio || 1); gcv.width = 150 * dpr; gcv.height = 74 * dpr; gg.scale(dpr, dpr);
    let th = 0, hist = [], said = false;
    sc.loop((dt, t) => {
        const { f, N, B } = ctl.vals, w = 2 * Math.PI * f;
        th += w * dt;
        // θ = 0: the coil's face looks at the poles (most flux, ε = 0); θ = 90°: its plane lies along the field (ε largest)
        coil.rotation.y = th + Math.PI / 2;
        const emax = N * B * A * w, e = emax * Math.sin(th);
        cu.emissive.setRGB(Math.abs(Math.sin(th)) * 0.5, Math.abs(Math.sin(th)) * 0.25, 0);
        hist.push(e / Math.max(emax, 1e-9)); if (hist.length > 140) hist.shift();
        gg.clearRect(0, 0, 150, 74); gg.fillStyle = 'rgba(15,23,42,.7)'; gg.fillRect(0, 0, 150, 74);
        gg.strokeStyle = '#334155'; gg.beginPath(); gg.moveTo(4, 37); gg.lineTo(146, 37); gg.stroke();
        gg.strokeStyle = '#34D399'; gg.lineWidth = 2; gg.beginPath(); hist.forEach((y, i) => { const X = 4 + i, Y = 37 - y * 30; i ? gg.lineTo(X, Y) : gg.moveTo(X, Y); }); gg.stroke();
        gg.fillStyle = '#94A3B8'; gg.font = '600 10px system-ui'; gg.fillText('ε', 6, 12);
        const deg = ((th * 180 / Math.PI) % 360 + 360) % 360;
        if (!said && t > 2) { said = true; kit.tip(st.el, 'ε = NBAω sinωt: كل دورة كاملة يعطي موجة جيبية كاملة'); }
        st.hud(['ε = ' + e.toFixed(2) + ' V', 'θ = ' + deg.toFixed(0) + '°']);
        out.set([['ε العظمى = NBAω', emax.toFixed(2) + ' V'], ['ε الآنية', e.toFixed(2) + ' V'], ['السرعة الزاوية ω', w.toFixed(2) + ' rad/s'], ['مساحة الملف', '200 cm²']]);
    });
    return () => sc.stop();
}

// ---------- 4. the transformer ----------
function transMount(box, kit) {
    const st = stage(box, 250);
    const ctl = sliders(box, [
        { k: 'Vp', t: 'الفولطية الابتدائية Vp', min: 10, max: 240, step: 10, v: 220, fmt: (x) => x + ' V' },
        { k: 'Np', t: 'لفات الابتدائي Np', min: 50, max: 1000, step: 50, v: 1000, fmt: (x) => x },
        { k: 'Ns', t: 'لفات الثانوي Ns', min: 50, max: 2000, step: 50, v: 100, fmt: (x) => x },
        { k: 'R', t: 'مقاومة الحمل', min: 2, max: 200, step: 2, v: 22, fmt: (x) => x + ' Ω' },
    ], (v, k) => { if (k === 'Ns' || k === 'Np') kit.tip(st.el, v.Ns > v.Np ? 'رافعة للفولطية: Ns أكبر من Np، فالفولطية تزيد والتيار يقل' : v.Ns < v.Np ? 'خافضة للفولطية: Ns أصغر من Np، فالفولطية تقل والتيار يزيد' : 'Ns = Np: الفولطية نفسها'); });
    const out = readouts(box);
    note(box, 'المحولة تشتغل بالتيار المتناوب بس: الفيض المتغير بالقلب الحديدي يحث قوة دافعة بالملف الثانوي.');
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const { Vp, Np, Ns, R } = ctl.vals, Vs = Vp * Ns / Np, Is = Vs / R, Ip = Is * Ns / Np;
        const cx = W / 2, cy = H / 2 + 6, cw = Math.min(220, W - 120), chh = 150, th = 24;
        g.fillStyle = '#475569'; g.fillRect(cx - cw / 2, cy - chh / 2, cw, chh); g.fillStyle = '#0B1220'; g.fillRect(cx - cw / 2 + th, cy - chh / 2 + th, cw - 2 * th, chh - 2 * th);
        // flux going round the core
        g.fillStyle = 'rgba(253,230,138,.85)';
        const per = 2 * (cw - th) + 2 * (chh - th), n = 16, sp = Math.sin(t * 4);
        for (let i = 0; i < n; i++) {
            let p = (((t * 50 + i * per / n) % per) + per) % per, px, py; const L = cx - cw / 2 + th / 2, T = cy - chh / 2 + th / 2, Rr = cx + cw / 2 - th / 2, B = cy + chh / 2 - th / 2;
            if (p < Rr - L) { px = L + p; py = T; } else if ((p -= Rr - L) < B - T) { px = Rr; py = T + p; } else if ((p -= B - T) < Rr - L) { px = Rr - p; py = B; } else { p -= Rr - L; px = L; py = B - p; }
            g.globalAlpha = 0.35 + 0.65 * Math.abs(sp); g.beginPath(); g.arc(px, py, 2.4, 0, 7); g.fill(); g.globalAlpha = 1;
        }
        const winding = (x, turns, c) => { const k = Math.max(3, Math.min(16, Math.round(turns / 60))); for (let i = 0; i < k; i++) { const y = cy - chh / 2 + 10 + i * (chh - 20) / k; g.strokeStyle = c; g.lineWidth = 3; g.beginPath(); g.ellipse(x, y, th / 2 + 8, 4, 0, 0, Math.PI * 2); g.stroke(); } };
        winding(cx - cw / 2 + th / 2, Np, '#F59E0B'); winding(cx + cw / 2 - th / 2, Ns, '#38BDF8');
        g.fillStyle = '#94A3B8'; g.font = '700 12px system-ui'; g.textAlign = 'center';
        g.fillText('الابتدائي', cx - cw / 2 + th / 2, cy + chh / 2 + 18); g.fillText('الثانوي', cx + cw / 2 - th / 2, cy + chh / 2 + 18);
        // bulb on the secondary
        const glow = Math.min(1, Vs / 240);
        const bx = cx + cw / 2 + 34, by = cy;
        g.fillStyle = 'rgba(253,224,71,' + (0.1 + 0.85 * glow) + ')'; g.beginPath(); g.arc(bx, by, 9 + 16 * glow, 0, 7); g.fill();
        g.fillStyle = '#0B1220'; g.beginPath(); g.arc(bx, by, 8, 0, 7); g.fill(); g.strokeStyle = '#E2E8F0'; g.lineWidth = 1.5; g.stroke();
        g.fillStyle = '#E2E8F0'; g.font = '700 13px system-ui'; g.fillText(Vp + ' V ~', cx - cw / 2 - 36, cy + 4); g.fillText(Vs.toFixed(1) + ' V', bx, by - 30);
        const kind = Ns > Np ? 'رافعة' : Ns < Np ? 'خافضة' : 'متساوية';
        st.hud(['Vs = ' + Vs.toFixed(1) + ' V', kind]);
        out.set([['فولطية الثانوي Vs', Vs.toFixed(2) + ' V'], ['نوع المحولة', kind], ['تيار الثانوي Is', kit.si(Is, 'A')], ['تيار الابتدائي Ip', kit.si(Ip, 'A')], ['القدرة (مثالية)', kit.si(Vs * Is, 'W')], ['نسبة اللفات Ns/Np', (Ns / Np).toFixed(2)]]);
    });
    return () => cv.stop();
}

// ---------- laws ----------
const fr = (a, b) => `<span class="fr"><span>${a}</span><span>${b}</span></span>`;
const laws = [
    { g: 'الفيض المغناطيسي', l: [
        { t: 'الفيض المغناطيسي', f: 'Φ<sub>B</sub> = B A cos θ', s: '<b>Φ</b> (Wb ويبر = T·m²) · <b>B</b> كثافة الفيض (T تسلا) · <b>A</b> المساحة (m²) · <b>θ</b> الزاوية بين B والعمود على السطح', n: 'أعظم فيض لمن السطح عمودي على المجال (θ = 0)، وصفر لمن السطح موازي للمجال (θ = 90°).', star: 1, c: [['B', 'T', 0.5], ['A', 'cm²', 200], ['θ', '°', 60]], fn: (b, a, t) => (b * a * 1e-4 * Math.cos(t * Math.PI / 180) * 1000).toFixed(3) + ' mWb' },
    ] },
    { g: 'قانون فاراداي ولنز', l: [
        { t: 'قانون فاراداي في الحث', f: 'ε<sub>ind</sub> = −N ' + fr('ΔΦ<sub>B</sub>', 'Δt'), s: '<b>N</b> عدد اللفات · <b>ΔΦ/Δt</b> المعدل الزمني لتغير الفيض', n: 'الإشارة السالبة تعبر عن قانون لنز: التيار المحتث يكون باتجاه يعاكس التغير المسبب له.', star: 1, c: [['N', '', 100], ['ΔΦ', 'mWb', 4], ['Δt', 's', 0.2]], fn: (n, f, t) => (n * f * 1e-3 / t).toFixed(3) + ' V' },
        { t: 'التيار المحتث', f: 'I<sub>ind</sub> = ' + fr('ε<sub>ind</sub>', 'R'), c: [['ε', 'V', 2], ['R', 'Ω', 10]], fn: (e, r) => (e / r).toFixed(3) + ' A' },
    ] },
    { g: 'القوة الدافعة الكهربائية الحركية', l: [
        { t: 'ساق تتحرك عمودياً على المجال', f: 'ε<sub>motional</sub> = v B L', s: '<b>v</b> سرعة الساق (m/s) · <b>L</b> طول الساق (m) · <b>B</b> (T)', star: 1, c: [['v', 'm/s', 4], ['B', 'T', 0.5], ['L', 'm', 0.3]], fn: (v, b, l) => (v * b * l).toFixed(3) + ' V' },
        { t: 'القوة المغناطيسية المعاكسة على الساق', f: 'F = B I L', s: 'تعاكس اتجاه الحركة (قانون لنز)، والقدرة المبذولة <b>P = F v = I²R</b>', star: 1, c: [['B', 'T', 0.5], ['I', 'A', 2], ['L', 'm', 0.3]], fn: (b, i, l) => (b * i * l).toFixed(3) + ' N' },
    ] },
    { g: 'المولدة الكهربائية', l: [
        { t: 'القوة الدافعة الآنية', f: 'ε<sub>ind</sub> = N B A ω sin ωt', s: '<b>ω = 2πf</b> السرعة الزاوية (rad/s) · <b>f</b> التردد (Hz)', star: 1, c: [['N', '', 100], ['B', 'T', 0.4], ['A', 'cm²', 200], ['f', 'Hz', 50], ['t', 'ms', 2.5]], fn: (n, b, a, f, t) => (n * b * a * 1e-4 * 2 * Math.PI * f * Math.sin(2 * Math.PI * f * t * 1e-3)).toFixed(2) + ' V' },
        { t: 'القوة الدافعة العظمى', f: 'ε<sub>max</sub> = N B A ω', n: 'تكون عظمى لمن مستوى الملف موازي للمجال، وصفر لمن يكون عمودي عليه.', star: 1, c: [['N', '', 100], ['B', 'T', 0.4], ['A', 'cm²', 200], ['f', 'Hz', 50]], fn: (n, b, a, f) => (n * b * a * 1e-4 * 2 * Math.PI * f).toFixed(2) + ' V' },
        { t: 'المحرك: القوة الدافعة المضادة', f: 'I = ' + fr('ΔV − ε<sub>back</sub>', 'R'), s: 'لمن المحرك يدور يتولد بملفه ε<sub>back</sub> تعاكس فولطية المصدر، فيقل التيار', c: [['ΔV', 'V', 120], ['εback', 'V', 100], ['R', 'Ω', 5]], fn: (v, e, r) => ((v - e) / r).toFixed(2) + ' A' },
    ] },
    { g: 'المحولة الكهربائية', l: [
        { t: 'نسبة التحويل', f: fr('V<sub>s</sub>', 'V<sub>p</sub>') + ' = ' + fr('N<sub>s</sub>', 'N<sub>p</sub>'), s: 'رافعة إذا N<sub>s</sub> > N<sub>p</sub> · خافضة إذا N<sub>s</sub> < N<sub>p</sub>', star: 1, c: [['Vp', 'V', 220], ['Np', '', 1000], ['Ns', '', 50]], fn: (v, p, s) => (v * s / p).toFixed(2) + ' V' },
        { t: 'المحولة المثالية', f: 'V<sub>p</sub> I<sub>p</sub> = V<sub>s</sub> I<sub>s</sub>  ⟹  ' + fr('I<sub>p</sub>', 'I<sub>s</sub>') + ' = ' + fr('N<sub>s</sub>', 'N<sub>p</sub>'), star: 1, c: [['Is', 'A', 5], ['Np', '', 1000], ['Ns', '', 50]], fn: (i, p, s) => (i * s / p).toFixed(3) + ' A' },
        { t: 'كفاءة المحولة', f: 'η = ' + fr('P<sub>out</sub>', 'P<sub>in</sub>') + ' × 100%', s: 'الخسائر بسبب التيارات الدوامة (تقل بتقسيم القلب لصفائح معزولة) ومقاومة الأسلاك والتخلف المغناطيسي', c: [['Pout', 'W', 900], ['Pin', 'W', 1000]], fn: (o, i) => (o / i * 100).toFixed(1) + ' %' },
    ] },
    { g: 'الحث الذاتي والمتبادل', l: [
        { t: 'القوة الدافعة المحتثة ذاتياً', f: 'ε<sub>ind</sub> = −L ' + fr('ΔI', 'Δt'), s: '<b>L</b> معامل الحث الذاتي (H هنري)', star: 1, c: [['L', 'mH', 50], ['ΔI', 'A', 2], ['Δt', 'ms', 10]], fn: (l, i, t) => (l * 1e-3 * i / (t * 1e-3)).toFixed(2) + ' V' },
        { t: 'معامل الحث الذاتي', f: 'L = ' + fr('N Φ<sub>B</sub>', 'I'), c: [['N', '', 200], ['Φ', 'mWb', 0.5], ['I', 'A', 2]], fn: (n, f, i) => (n * f * 1e-3 / i * 1000).toFixed(2) + ' mH' },
        { t: 'الطاقة المختزنة في المحث', f: 'PE = ½ L I<sup>2</sup>', s: 'تنخزن بالمجال المغناطيسي للملف', star: 1, c: [['L', 'mH', 50], ['I', 'A', 2]], fn: (l, i) => (0.5 * l * 1e-3 * i * i * 1000).toFixed(2) + ' mJ' },
        { t: 'الحث المتبادل', f: 'ε<sub>2</sub> = −M ' + fr('ΔI<sub>1</sub>', 'Δt'), s: '<b>M</b> معامل الحث المتبادل (H) بين ملفين متجاورين', c: [['M', 'mH', 20], ['ΔI₁', 'A', 3], ['Δt', 'ms', 6]], fn: (m, i, t) => (m * 1e-3 * i / (t * 1e-3)).toFixed(2) + ' V' },
    ] },
];

const acts = [
    { t: 'نشاط: تجربة فاراداي (المغناطيس والملف)', tools: 'ملف سلكي، مغناطيس مستقيم، كلفانوميتر صفره بالوسط', steps: ['اربط طرفي الملف بالكلفانوميتر.', 'قرّب القطب الشمالي للمغناطيس من الملف بسرعة: المؤشر ينحرف لجهة.', 'وقّف المغناطيس داخل الملف: المؤشر يرجع للصفر.', 'بعّد المغناطيس: المؤشر ينحرف للجهة المعاكسة.', 'كرر بسرعة أكبر أو بملف عدد لفاته أكثر: الانحراف يكبر.'], res: 'تتولد قوة دافعة وتيار محتث بالملف بس لمن يتغير الفيض المغناطيسي خلاله. ومقدارها يتناسب مع عدد اللفات والمعدل الزمني لتغير الفيض.', sim: 'faraday' },
    { t: 'نشاط: قانون لنز', tools: 'ملف موصول بكلفانوميتر، مغناطيس', steps: ['قرّب القطب الشمالي للملف: الوجه القريب من الملف يصير قطب شمالي يتنافر وياه.', 'بعّد المغناطيس: الوجه القريب يصير قطب جنوبي يجذبه.'], res: 'التيار المحتث يكون باتجاه يولد مجالاً يعاكس التغير بالفيض المسبب له (حفظ الطاقة).', sim: 'faraday' },
    { t: 'نشاط: القوة الدافعة الحركية', tools: 'ساق موصلة تنزلق على سكتين داخل مجال مغناطيسي، أميتر', steps: ['حرّك الساق بسرعة ثابتة: الأميتر يقرا تيار.', 'زيد السرعة: التيار يزيد. اعكس الاتجاه: التيار ينعكس.', 'لاحظ: تحتاج قوة حتى تبقى الساق تتحرك لأن القوة المغناطيسية تعاكسها.'], res: 'ε = vBL، والقوة المعاكسة F = BIL، والشغل المبذول يتحول لطاقة كهربائية بالمقاومة.', sim: 'rod' },
    { t: 'نشاط: المولدة الكهربائية للتيار المتناوب', tools: 'ملف يدور بين قطبي مغناطيس، حلقتان زالقتان وفرشتان', steps: ['دوّر الملف بسرعة ثابتة وراقب الفولطية.', 'لاحظ أنها أعظم لمن مستوى الملف موازي للمجال وصفر لمن يكون عمودي.', 'زيد سرعة الدوران: تزيد الفولطية العظمى والتردد.'], res: 'المولدة تحول الطاقة الميكانيكية لطاقة كهربائية، و ε = NBAω sin ωt.', sim: 'gen' },
    { t: 'نشاط: الحث الذاتي', tools: 'ملف ذو قلب حديد، مصباح نيون مربوط على التوازي وياه، بطارية، مفتاح', steps: ['اغلق المفتاح: التيار ينمو تدريجياً بالملف.', 'افتح المفتاح فجأة: مصباح النيون يتوهج لحظياً.'], res: 'تغير التيار بالملف يولد فيه قوة دافعة محتثة ذاتياً تعاكس التغير. عند الفتح يكون التغير سريع فتكون كبيرة وتكفي لتوهج المصباح.' },
    { t: 'نشاط: المحولة الكهربائية', tools: 'قلب حديدي، ملفان مختلفا عدد اللفات، مصدر تيار متناوب، مصباح', steps: ['اربط الابتدائي بالمصدر المتناوب والمصباح بالثانوي: المصباح يضوي.', 'غيّر عدد لفات الثانوي: تتغير إضاءة المصباح.', 'جرب مصدر تيار مستمر: المصباح ما يضوي (ما أكو تغير بالفيض).'], res: 'Vs/Vp = Ns/Np، والمحولة تشتغل بالتيار المتناوب بس.', sim: 'trans' },
];

const quiz = [
    { q: 'ملف عدد لفاته 200 تغير الفيض خلاله من 0 إلى 0.03 Wb خلال 0.1 s. مقدار القوة الدافعة المحتثة:', o: ['60 V', '6 V', '0.6 V'], a: 0, w: 'ε = NΔΦ/Δt = 200 × 0.03 / 0.1 = 60 V.' },
    { q: 'مغناطيس ساكن داخل ملف موصول بكلفانوميتر. قراءة الكلفانوميتر:', o: ['أعظم ما يمكن', 'صفر', 'تتذبذب'], a: 1, w: 'ما أكو تغير بالفيض فما تتولد قوة دافعة محتثة.' },
    { q: 'ساق طولها 0.5 m تتحرك بسرعة 4 m/s عمودياً على مجال 0.2 T. القوة الدافعة الحركية:', o: ['0.4 V', '4 V', '0.1 V'], a: 0, w: 'ε = vBL = 4 × 0.2 × 0.5 = 0.4 V.' },
    { q: 'قانون لنز هو نتيجة لمبدأ حفظ:', o: ['الشحنة', 'الطاقة', 'الزخم'], a: 1, w: 'لو التيار المحتث يساعد التغير بدل ما يعاكسه، نحصل طاقة من لا شيء.' },
    { q: 'بالمولدة، القوة الدافعة الآنية تكون أعظم لمن مستوى الملف:', o: ['عمودي على المجال', 'موازي للمجال', 'بزاوية 45°'], a: 1, w: 'لمن المستوى موازي للمجال يكون الفيض صفر لكن معدل تغيره أعظم، فـ ε أعظم.' },
    { q: 'محولة مثالية فيها Np = 500 و Ns = 2500، ربط الابتدائي بـ 220 V. فولطية الثانوي:', o: ['44 V', '1100 V', '220 V'], a: 1, w: 'Vs = Vp × Ns/Np = 220 × 5 = 1100 V (محولة رافعة).' },
    { q: 'المحولة الرافعة للفولطية تكون فيها:', o: ['Ip أكبر من Is', 'Ip أصغر من Is', 'Ip = Is'], a: 0, w: 'بالمثالية VpIp = VsIs، الفولطية ارتفعت فالتيار بالثانوي أصغر، يعني Ip أكبر.' },
    { q: 'يُصنع قلب المحولة من صفائح حديد معزولة عن بعض لتقليل:', o: ['التيارات الدوامة', 'عدد اللفات', 'التردد'], a: 0, w: 'الصفائح المعزولة تقطع مسارات التيارات الدوامة فتقل الطاقة الضائعة كحرارة.' },
    { q: 'محث معامل حثه 0.2 H يمر فيه تيار 3 A. الطاقة المختزنة فيه:', o: ['0.9 J', '0.3 J', '1.8 J'], a: 0, w: 'PE = ½LI² = ½ × 0.2 × 9 = 0.9 J.' },
];

export default {
    sims: [
        { id: 'faraday', t: 'تجربة فاراداي', d: 'حرّك المغناطيس داخل الملف ولاحظ الكلفانوميتر واتجاه التيار.', mount: faradayMount },
        { id: 'rod', t: 'الساق المتحركة', d: 'ساق تنزلق على سكتين بمجال مغناطيسي: القوة الدافعة الحركية والقوة المعاكسة.', mount: rodMount },
        { id: 'gen', t: 'المولدة 3D', d: 'ملف يدور بين قطبي مغناطيس ويولد تيار متناوب جيبي.', mount: genMount },
        { id: 'trans', t: 'المحولة', d: 'غيّر عدد اللفات وشوف المحولة رافعة لو خافضة والفولطية والتيار.', mount: transMount },
    ],
    laws, acts, quiz,
};
