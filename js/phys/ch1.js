// الفصل الأول: المتسعات. Simulations: the parallel-plate capacitor in 3D (area, gap, voltage, dielectric, battery on/off),
// capacitors in series and in parallel, and charging / discharging through a resistor. Then the laws, the activities, a quiz.
import { THREE, stage, scene3d, canvas2d, sliders, choice, readouts, note, plot } from './ui.js';

const E0 = 8.85e-12;

// ---------- 1. the parallel-plate capacitor (3D) ----------
function capMount(box, kit) {
    const st = stage(box, 300);
    const sc = scene3d(st, { cam: [5.6, 1.8, 6.2], min: 5, max: 14 });
    const { S } = sc;
    const plateM = () => new THREE.MeshStandardMaterial({ color: 0xcbd5e1, metalness: 0.85, roughness: 0.28 });
    const pA = new THREE.Mesh(new THREE.BoxGeometry(1, 0.12, 1), plateM()), pB = new THREE.Mesh(new THREE.BoxGeometry(1, 0.12, 1), plateM());
    S.add(pA, pB);
    const glowA = new THREE.Mesh(new THREE.BoxGeometry(1.02, 0.02, 1.02), new THREE.MeshBasicMaterial({ color: 0xef4444, transparent: true, opacity: 0 }));
    const glowB = new THREE.Mesh(new THREE.BoxGeometry(1.02, 0.02, 1.02), new THREE.MeshBasicMaterial({ color: 0x3b82f6, transparent: true, opacity: 0 }));
    S.add(glowA, glowB);
    const diel = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), new THREE.MeshStandardMaterial({ color: 0xf59e0b, transparent: true, opacity: 0.32, roughness: 0.3 }));
    S.add(diel);
    const N = 64, chg = new THREE.InstancedMesh(new THREE.SphereGeometry(0.055, 10, 8), new THREE.MeshStandardMaterial({ color: 0xffffff }), N * 2);
    const col = new THREE.Color();
    for (let i = 0; i < N * 2; i++) chg.setColorAt(i, col.set(i < N ? 0xef4444 : 0x3b82f6));
    S.add(chg);
    const FL = 25, fGeo = new THREE.BufferGeometry(), fPos = new Float32Array(FL * 6);
    fGeo.setAttribute('position', new THREE.BufferAttribute(fPos, 3));
    const fLines = new THREE.LineSegments(fGeo, new THREE.LineBasicMaterial({ color: 0xfde68a, transparent: true, opacity: 0.8 }));
    S.add(fLines);
    const arrows = new THREE.InstancedMesh(new THREE.ConeGeometry(0.05, 0.14, 8), new THREE.MeshBasicMaterial({ color: 0xfde68a }), FL);
    S.add(arrows);
    const bat = new THREE.Mesh(new THREE.CylinderGeometry(0.22, 0.22, 0.9, 24), new THREE.MeshStandardMaterial({ color: 0x0f766e, metalness: 0.3, roughness: 0.4 }));
    S.add(bat);
    const wireM = new THREE.MeshStandardMaterial({ color: 0x94a3b8, metalness: 0.6, roughness: 0.4 });
    const wires = [0, 1, 2, 3].map(() => { const w = new THREE.Mesh(new THREE.CylinderGeometry(0.025, 0.025, 1, 8), wireM); S.add(w); return w; });
    const up = new THREE.Vector3(0, 1, 0);
    const seg = (w, a, b) => { const v = new THREE.Vector3().subVectors(b, a), L = v.length(); w.scale.set(1, Math.max(0.001, L), 1); w.position.copy(a).addScaledVector(v, 0.5); w.quaternion.setFromUnitVectors(up, v.normalize()); };

    const s = { on: true, Q: 0 };
    const calc = (v) => {
        const C = v.k * E0 * (v.A * 1e-4) / (v.d * 1e-3);
        const Q = s.on ? C * v.V : s.Q, V = Q / C;
        return { C, Q, V, E: V / (v.d * 1e-3), U: 0.5 * C * V * V };
    };
    const ctl = sliders(box, [
        { k: 'A', t: 'المساحة A', min: 200, max: 1200, step: 50, v: 600, fmt: (x) => x + ' cm²' },
        { k: 'd', t: 'البُعد d', min: 1, max: 8, step: 0.1, v: 4, fmt: (x) => x.toFixed(1) + ' mm' },
        { k: 'V', t: 'الفولطية ΔV', min: 1, max: 24, step: 1, v: 12, fmt: (x) => (s.on ? x : calc(ctl.vals).V).toFixed(s.on ? 0 : 2) + ' V' },
        { k: 'k', t: 'العازل κ', min: 1, max: 6, step: 0.1, v: 1, fmt: (x) => x.toFixed(1) },
    ], (v, k) => {
        const r = calc(v);
        if (k === 'k') kit.tip(st.el, s.on ? 'البطارية متصلة: ΔV ثابتة، العازل يكبّر السعة فتزيد الشحنة' : 'البطارية مفصولة: Q ثابتة، العازل يكبّر السعة فيقل فرق الجهد والمجال');
        else if (k === 'd') kit.tip(st.el, 'السعة تتناسب عكسياً مع البعد بين الصفيحتين');
        else if (k === 'A') kit.tip(st.el, 'السعة تتناسب طردياً مع المساحة المتقابلة');
        show(r);
    });
    const sw = choice(box, [['on', 'البطارية متصلة'], ['off', 'افصل البطارية']], 'on', (k) => {
        if (k === 'off') { s.Q = calc(ctl.vals).Q; s.on = false; kit.tip(st.el, 'فصلت البطارية: الشحنة تبقى محبوسة على الصفيحتين'); }
        else { s.on = true; kit.tip(st.el, 'ربطت البطارية: فرق الجهد رجع ' + ctl.vals.V + ' V'); }
        ctl.disable('V', !s.on); ctl.refresh(); show(calc(ctl.vals));
    });
    const out = readouts(box);
    const show = (r) => {
        out.set([['السعة C', kit.si(r.C, 'F')], ['الشحنة Q', kit.si(r.Q, 'C')], ['فرق الجهد ΔV', r.V.toFixed(2) + ' V'], ['المجال E', kit.si(r.E, 'V/m')], ['الطاقة PE', kit.si(r.U, 'J')], ['الثابت', s.on ? 'ΔV (متصلة)' : 'Q (مفصولة)']]);
        st.hud(['C = ' + kit.si(r.C, 'F'), 'Q = ' + kit.si(r.Q, 'C'), 'κ = ' + ctl.vals.k.toFixed(1)]);
    };
    show(calc(ctl.vals));
    note(box, 'لف المجسم بإصبعك وقرّب وبعّد. الكرات الحمراء شحنات موجبة والزرقاء سالبة، والأسهم الصفر خطوط المجال من الموجب للسالب.');
    const m = { side: 1, gap: 1, di: 0 }, tmp = new THREE.Object3D();
    sc.loop((dt, t) => {
        const v = ctl.vals, r = calc(v);
        const side = Math.sqrt(v.A) / 9.5, gap = 0.25 + v.d * 0.32, dt2 = (v.k - 1) / 5;
        m.side += (side - m.side) * 0.15; m.gap += (gap - m.gap) * 0.15; m.di += (dt2 - m.di) * 0.12;
        const S2 = m.side, g = m.gap;
        pA.scale.set(S2, 1, S2); pB.scale.set(S2, 1, S2); pA.position.y = g / 2 + 0.06; pB.position.y = -g / 2 - 0.06;
        glowA.scale.set(S2, 1, S2); glowB.scale.set(S2, 1, S2); glowA.position.y = g / 2 - 0.005; glowB.position.y = -g / 2 + 0.005;
        const qn = Math.min(1, r.Q / 6e-9);
        glowA.material.opacity = glowB.material.opacity = 0.12 + 0.55 * qn;
        const fill = Math.min(1, m.di * 1.6 + 0.02);
        diel.visible = m.di > 0.01; diel.scale.set(S2 * 0.96 * fill, g * 0.92, S2 * 0.96); diel.position.x = S2 * 0.48 * (1 - fill);
        const n = Math.round(4 + qn * (N - 4)), cols = 8;
        for (let i = 0; i < N; i++) {
            const x = ((i % cols) + 0.5) / cols - 0.5, z = (Math.floor(i / cols) + 0.5) / cols - 0.5, sc2 = i < n ? 1 : 0.0001;
            tmp.rotation.set(0, 0, 0); tmp.scale.setScalar(sc2);
            tmp.position.set(x * S2 * 0.9, g / 2 - 0.07, z * S2 * 0.9); tmp.updateMatrix(); chg.setMatrixAt(i, tmp.matrix);
            tmp.position.y = -g / 2 + 0.07; tmp.updateMatrix(); chg.setMatrixAt(N + i, tmp.matrix);
        }
        chg.instanceMatrix.needsUpdate = true;
        const en = Math.min(1, r.E / 8000), fl = Math.max(4, Math.round(FL * (0.2 + 0.8 * en)));
        for (let i = 0; i < FL; i++) {
            const x = (((i % 5) + 0.5) / 5 - 0.5) * S2 * 0.8, z = ((Math.floor(i / 5) + 0.5) / 5 - 0.5) * S2 * 0.8, vis = i < fl;
            fPos.set([x, vis ? g / 2 - 0.1 : 0, z, x, vis ? -g / 2 + 0.1 : 0, z], i * 6);
            const ph = (t * (0.5 + en * 1.5) + i * 0.37) % 1;
            tmp.position.set(x, g / 2 - 0.12 - ph * (g - 0.24), z); tmp.rotation.set(Math.PI, 0, 0); tmp.scale.setScalar(vis ? 1 : 0.0001); tmp.updateMatrix(); arrows.setMatrixAt(i, tmp.matrix);
        }
        fGeo.attributes.position.needsUpdate = true; arrows.instanceMatrix.needsUpdate = true; fLines.material.opacity = 0.25 + 0.6 * en;
        const bx = S2 / 2 + 1.3, cut = s.on ? 0 : 0.35;
        bat.position.set(bx, 0, 0); bat.material.color.set(s.on ? 0x0f766e : 0x475569);
        seg(wires[0], new THREE.Vector3(S2 / 2, g / 2 + 0.1, 0), new THREE.Vector3(bx, g / 2 + 0.1, 0));
        seg(wires[1], new THREE.Vector3(bx, g / 2 + 0.1, 0), new THREE.Vector3(bx, 0.45 + cut, 0));
        seg(wires[2], new THREE.Vector3(S2 / 2, -g / 2 - 0.1, 0), new THREE.Vector3(bx, -g / 2 - 0.1, 0));
        seg(wires[3], new THREE.Vector3(bx, -g / 2 - 0.1, 0), new THREE.Vector3(bx, -0.45, 0));
    });
    return () => sc.stop();
}

// ---------- 2. series and parallel ----------
function comboMount(box, kit) {
    const st = stage(box, 260);
    let mode = 'ser';
    const calc = (v) => {
        const C = [v.c1, v.c2, v.c3].map((x) => x * 1e-6);
        if (mode === 'ser') {
            const Ce = 1 / (1 / C[0] + 1 / C[1] + 1 / C[2]), Q = Ce * v.V;
            return { Ce, Q: [Q, Q, Q], V: C.map((c) => Q / c), Qt: Q };
        }
        const Ce = C[0] + C[1] + C[2];
        return { Ce, Q: C.map((c) => c * v.V), V: [v.V, v.V, v.V], Qt: Ce * v.V };
    };
    const ctl = sliders(box, [
        { k: 'c1', t: 'C₁', min: 1, max: 12, step: 1, v: 6, fmt: (x) => x + ' µF' },
        { k: 'c2', t: 'C₂', min: 1, max: 12, step: 1, v: 3, fmt: (x) => x + ' µF' },
        { k: 'c3', t: 'C₃', min: 1, max: 12, step: 1, v: 2, fmt: (x) => x + ' µF' },
        { k: 'V', t: 'البطارية ΔV', min: 2, max: 24, step: 1, v: 12, fmt: (x) => x + ' V' },
    ], () => show());
    choice(box, [['ser', 'توالي'], ['par', 'توازي']], 'ser', (k) => { mode = k; kit.tip(st.el, k === 'ser' ? 'التوالي: الشحنة نفسها على كل متسعة، والفولطيات تنجمع' : 'التوازي: فرق الجهد نفسه على كل متسعة، والشحنات تنجمع'); show(); });
    const out = readouts(box);
    const show = () => {
        const r = calc(ctl.vals);
        out.set([['السعة المكافئة', kit.si(r.Ce, 'F')], ['الشحنة الكلية', kit.si(r.Qt, 'C')], ['Q₁ · ΔV₁', kit.si(r.Q[0], 'C') + ' · ' + r.V[0].toFixed(2) + 'V'], ['Q₂ · ΔV₂', kit.si(r.Q[1], 'C') + ' · ' + r.V[1].toFixed(2) + 'V'], ['Q₃ · ΔV₃', kit.si(r.Q[2], 'C') + ' · ' + r.V[2].toFixed(2) + 'V'], ['الطاقة الكلية', kit.si(0.5 * r.Ce * ctl.vals.V ** 2, 'J')]]);
        st.hud(['C_eq = ' + kit.si(r.Ce, 'F'), mode === 'ser' ? 'Q متساوية' : 'ΔV متساوية']);
    };
    show();
    const cols = ['#38BDF8', '#A78BFA', '#F472B6'];
    // a capacitor symbol (two plates) at x,y, vertical or horizontal, filled by its share of charge
    const capSym = (g, x, y, horiz, q, qMax, label, c) => {
        const L = 30, gap = 10, f = Math.min(1, q / qMax);
        g.save(); g.translate(x, y); if (!horiz) g.rotate(Math.PI / 2);
        g.strokeStyle = '#E2E8F0'; g.lineWidth = 4;
        g.beginPath(); g.moveTo(-gap / 2, -L / 2); g.lineTo(-gap / 2, L / 2); g.moveTo(gap / 2, -L / 2); g.lineTo(gap / 2, L / 2); g.stroke();
        g.fillStyle = 'rgba(239,68,68,' + (0.25 + 0.75 * f) + ')'; g.fillRect(-gap / 2 - 6, -L / 2 * f, 3, L * f);
        g.fillStyle = 'rgba(59,130,246,' + (0.25 + 0.75 * f) + ')'; g.fillRect(gap / 2 + 3, -L / 2 * f, 3, L * f);
        g.restore();
        g.fillStyle = c; g.font = '700 12px system-ui'; g.textAlign = 'center'; g.fillText(label, x + (horiz ? 0 : 26), y + (horiz ? -24 : 4));
    };
    const cv = canvas2d(st, (g, W, H, dt, t) => {
        const r = calc(ctl.vals), qMax = Math.max(...r.Q);
        const L = 40, R = W - 40, T = 86, B = H - 30;
        g.strokeStyle = '#64748B'; g.lineWidth = 2.5; g.lineJoin = 'round';
        // battery on the left side
        const by = (T + B) / 2;
        g.beginPath(); g.moveTo(L, T); g.lineTo(L, by - 12); g.moveTo(L, by + 12); g.lineTo(L, B); g.stroke();
        g.strokeStyle = '#E2E8F0'; g.lineWidth = 4; g.beginPath(); g.moveTo(L - 14, by - 6); g.lineTo(L + 14, by - 6); g.stroke(); g.lineWidth = 2.5; g.beginPath(); g.moveTo(L - 8, by + 6); g.lineTo(L + 8, by + 6); g.stroke();
        g.fillStyle = '#94A3B8'; g.font = '600 12px system-ui'; g.textAlign = 'left'; g.fillText(ctl.vals.V + ' V', L + 18, by + 4);
        g.strokeStyle = '#64748B'; g.lineWidth = 2.5;
        if (mode === 'ser') {
            g.beginPath(); g.moveTo(L, T); g.lineTo(R, T); g.lineTo(R, B); g.lineTo(L, B); g.stroke();
            const xs = [L + (R - L) * 0.25, L + (R - L) * 0.5, L + (R - L) * 0.75];
            xs.forEach((x, i) => { g.fillStyle = '#0B1220'; g.fillRect(x - 9, T - 18, 18, 36); capSym(g, x, T, true, r.Q[i], qMax, 'C' + (i + 1), cols[i]); g.fillStyle = cols[i]; g.font = '600 11px system-ui'; g.textAlign = 'center'; g.fillText(r.V[i].toFixed(1) + ' V', x, T + 34); });
        } else {
            const xs = [L + (R - L) * 0.4, L + (R - L) * 0.65, R];
            g.beginPath(); g.moveTo(L, T); g.lineTo(R, T); g.moveTo(L, B); g.lineTo(R, B); xs.forEach((x) => { g.moveTo(x, T); g.lineTo(x, B); }); g.stroke();
            xs.forEach((x, i) => { const y = (T + B) / 2; g.fillStyle = '#0B1220'; g.fillRect(x - 18, y - 9, 36, 18); capSym(g, x, y, false, r.Q[i], qMax, 'C' + (i + 1), cols[i]); g.fillStyle = cols[i]; g.font = '600 11px system-ui'; g.textAlign = 'center'; g.fillText(kit.si(r.Q[i], 'C', 1), x - (i === 2 ? 30 : 0), y + 38); });
        }
        // charge carriers running round the circuit
        g.fillStyle = 'rgba(253,230,138,.85)';
        const per = 2 * (R - L) + 2 * (B - T), k = 14;
        for (let i = 0; i < k; i++) {
            let p = ((t * 40 + i * per / k) % per);
            let x, y;
            if (p < R - L) { x = L + p; y = T; } else if ((p -= R - L) < B - T) { x = R; y = T + p; } else if ((p -= B - T) < R - L) { x = R - p; y = B; } else { p -= R - L; x = L; y = B - p; }
            g.beginPath(); g.arc(x, y, 2, 0, 7); g.fill();
        }
    });
    return () => cv.stop();
}

// ---------- 3. charging and discharging through a resistor ----------
function rcMount(box, kit) {
    const st = stage(box, 280);
    let mode = 'ch', t0 = 0, v0 = 0, pts = [], ip = [];
    const ctl = sliders(box, [
        { k: 'R', t: 'المقاومة R', min: 1, max: 10, step: 0.5, v: 4, fmt: (x) => x + ' kΩ' },
        { k: 'C', t: 'السعة C', min: 100, max: 1000, step: 50, v: 500, fmt: (x) => x + ' µF' },
        { k: 'V', t: 'البطارية ΔV', min: 3, max: 12, step: 1, v: 9, fmt: (x) => x + ' V' },
    ], () => restart());
    let vc = 0, clock = 0;
    const restart = () => { v0 = vc; clock = 0; pts = []; ip = []; };
    choice(box, [['ch', 'شحن'], ['dis', 'تفريغ']], 'ch', (k) => { mode = k; restart(); kit.tip(st.el, k === 'ch' ? 'الشحن: التيار يبدأ كبير ويقل، وفرق جهد المتسعة يزيد لحد ما يساوي البطارية' : 'التفريغ: المتسعة تصير مصدر، والتيار ينعكس ويقل لحد الصفر'); });
    const out = readouts(box);
    note(box, 'المصباح يضوي بقوة التيار. المنحني الأخضر فرق جهد المتسعة والبرتقالي التيار.');
    const cv = canvas2d(st, (g, W, H, dt) => {
        const R = ctl.vals.R * 1e3, C = ctl.vals.C * 1e-6, V = ctl.vals.V, tau = R * C;
        clock += dt;
        vc = mode === 'ch' ? V + (v0 - V) * Math.exp(-clock / tau) : v0 * Math.exp(-clock / tau);
        const I = mode === 'ch' ? (V - vc) / R : -vc / R;
        if (!pts.length || clock - pts[pts.length - 1][0] > 0.04) { pts.push([clock, vc]); ip.push([clock, Math.abs(I) * R]); }
        const span = Math.max(5 * tau, 1);
        if (clock > span * 1.15) { clock = span * 1.15; }
        // circuit (top)
        const cx = 24, cw = W - 48, cy = 26, ch = 70;
        g.strokeStyle = '#64748B'; g.lineWidth = 2; g.strokeRect(cx, cy, cw, ch);
        g.fillStyle = '#0B1220'; g.fillRect(cx + cw * 0.18 - 14, cy - 3, 28, 6); g.fillRect(cx + cw * 0.55 - 8, cy - 14, 16, 28); g.fillRect(cx - 6, cy + ch / 2 - 14, 12, 28);
        // resistor zig-zag
        g.strokeStyle = '#E2E8F0'; g.lineWidth = 2; g.beginPath(); for (let i = 0; i <= 6; i++) { const x = cx + cw * 0.18 - 14 + i * 28 / 6, y = cy + (i % 2 ? -5 : 5) * (i && i < 6 ? 1 : 0); i ? g.lineTo(x, y) : g.moveTo(x, y); } g.stroke();
        g.fillStyle = '#94A3B8'; g.font = '600 11px system-ui'; g.textAlign = 'center'; g.fillText('R', cx + cw * 0.18, cy - 10);
        // capacitor
        g.strokeStyle = '#E2E8F0'; g.lineWidth = 3; g.beginPath(); g.moveTo(cx + cw * 0.55 - 5, cy - 12); g.lineTo(cx + cw * 0.55 - 5, cy + 12); g.moveTo(cx + cw * 0.55 + 5, cy - 12); g.lineTo(cx + cw * 0.55 + 5, cy + 12); g.stroke();
        g.fillText('C', cx + cw * 0.55, cy - 18);
        // battery (or a plain wire while discharging)
        if (mode === 'ch') { g.lineWidth = 3; g.beginPath(); g.moveTo(cx - 10, cy + ch / 2 - 5); g.lineTo(cx + 10, cy + ch / 2 - 5); g.stroke(); g.lineWidth = 2; g.beginPath(); g.moveTo(cx - 6, cy + ch / 2 + 5); g.lineTo(cx + 6, cy + ch / 2 + 5); g.stroke(); }
        else { g.strokeStyle = '#64748B'; g.lineWidth = 2; g.beginPath(); g.moveTo(cx, cy + ch / 2 - 14); g.lineTo(cx, cy + ch / 2 + 14); g.stroke(); }
        // bulb
        const bxp = cx + cw * 0.82, byp = cy + ch, glow = Math.min(1, Math.abs(I) / (V / R));
        g.fillStyle = 'rgba(253,224,71,' + (0.08 + 0.9 * glow * glow) + ')'; g.beginPath(); g.arc(bxp, byp, 11 + 14 * glow, 0, 7); g.fill();
        g.fillStyle = '#0B1220'; g.beginPath(); g.arc(bxp, byp, 9, 0, 7); g.fill(); g.strokeStyle = '#E2E8F0'; g.lineWidth = 1.5; g.stroke();
        // graph (bottom)
        plot(g, 34, 118, W - 52, H - 140, { xs: [0, span], ys: [0, V * 1.05], series: [{ c: '#34D399', pts }, { c: '#FB923C', pts: ip }], xl: 't (s)', yl: 'ΔV_C' });
        g.fillStyle = '#94A3B8'; g.font = '600 10px system-ui'; g.textAlign = 'center';
        const X = 34 + (tau / span) * (W - 52); g.strokeStyle = 'rgba(148,163,184,.5)'; g.setLineDash([3, 3]); g.beginPath(); g.moveTo(X, 118); g.lineTo(X, H - 22); g.stroke(); g.setLineDash([]); g.fillText('τ', X, 114);
        out.set([['فرق جهد المتسعة', vc.toFixed(2) + ' V'], ['التيار I', kit.si(I, 'A')], ['الشحنة Q', kit.si(C * vc, 'C')], ['ثابت الزمن τ = RC', tau.toFixed(2) + ' s']]);
        st.hud(['t = ' + clock.toFixed(1) + ' s', mode === 'ch' ? 'شحن' : 'تفريغ']);
    });
    return () => cv.stop();
}

// ---------- the laws (grouped as in the book) ----------
const fr = (a, b) => `<span class="fr"><span>${a}</span><span>${b}</span></span>`;
const laws = [
    { g: 'السعة الكهربائية', l: [
        { t: 'تعريف السعة', f: 'C = ' + fr('Q', 'ΔV'), s: '<b>C</b> السعة (F فاراد) · <b>Q</b> الشحنة (C كولوم) · <b>ΔV</b> فرق الجهد (V)', n: 'الفاراد = كولوم/فولت. السعة ثابتة للمتسعة نفسها، ما تتغير بتغير Q أو ΔV.', star: 1, c: [['Q', 'µC', 24], ['ΔV', 'V', 12]], fn: (q, v) => (q / v).toFixed(3) + ' µF' },
        { t: 'سعة المتسعة ذات الصفيحتين المتوازيتين (الفراغ)', f: 'C = ε<sub>0</sub> ' + fr('A', 'd'), s: '<b>ε₀</b> = 8.85×10⁻¹² C²/N·m² سماحية الفراغ · <b>A</b> المساحة المتقابلة (m²) · <b>d</b> البعد بين الصفيحتين (m)', star: 1, c: [['A', 'cm²', 100], ['d', 'mm', 2]], fn: (a, d) => (E0 * a * 1e-4 / (d * 1e-3) * 1e12).toFixed(2) + ' pF' },
        { t: 'المجال الكهربائي بين الصفيحتين', f: 'E = ' + fr('ΔV', 'd'), s: '<b>E</b> (V/m أو N/C) منتظم بين الصفيحتين', c: [['ΔV', 'V', 12], ['d', 'mm', 2]], fn: (v, d) => (v / (d * 1e-3)).toFixed(0) + ' V/m' },
    ] },
    { g: 'العازل الكهربائي', l: [
        { t: 'ثابت العزل', f: 'κ = ' + fr('C<sub>k</sub>', 'C'), s: '<b>C<sub>k</sub></b> السعة بوجود العازل · κ بدون وحدات وأكبر من 1 (للهواء ≈ 1)', star: 1, c: [['Ck', 'µF', 20], ['C', 'µF', 5]], fn: (a, b) => (a / b).toFixed(2) },
        { t: 'السعة بوجود العازل', f: 'C<sub>k</sub> = κ ε<sub>0</sub> ' + fr('A', 'd') + ' = κ C', s: 'السماحية <b>ε = κ ε₀</b>', star: 1, c: [['κ', '', 2], ['A', 'cm²', 100], ['d', 'mm', 2]], fn: (k, a, d) => (k * E0 * a * 1e-4 / (d * 1e-3) * 1e12).toFixed(2) + ' pF' },
        { t: 'إدخال عازل والبطارية متصلة', f: 'ΔV<sub>k</sub> = ΔV ,  Q<sub>k</sub> = κ Q', s: 'فرق الجهد ثابت (البطارية تفرضه) والشحنة تزداد بمقدار κ مرة', star: 1, c: [['Q', 'µC', 30], ['κ', '', 3]], fn: (q, k) => (q * k).toFixed(2) + ' µC' },
        { t: 'إدخال عازل والبطارية مفصولة', f: 'Q<sub>k</sub> = Q ,  ΔV<sub>k</sub> = ' + fr('ΔV', 'κ') + ' ,  E<sub>k</sub> = ' + fr('E', 'κ'), s: 'الشحنة محفوظة، وفرق الجهد والمجال يقلان بمقدار κ مرة', star: 1, c: [['ΔV', 'V', 120], ['κ', '', 4]], fn: (v, k) => (v / k).toFixed(2) + ' V' },
    ] },
    { g: 'ربط المتسعات', l: [
        { t: 'الربط على التوالي', f: fr('1', 'C<sub>eq</sub>') + ' = ' + fr('1', 'C<sub>1</sub>') + ' + ' + fr('1', 'C<sub>2</sub>') + ' + ' + fr('1', 'C<sub>3</sub>'), s: '<b>Q<sub>T</sub> = Q₁ = Q₂ = Q₃</b> · <b>ΔV<sub>T</sub> = ΔV₁ + ΔV₂ + ΔV₃</b> · السعة المكافئة أصغر من أصغر سعة', star: 1, c: [['C₁', 'µF', 6], ['C₂', 'µF', 3], ['C₃', 'µF', 2]], fn: (a, b, c) => (1 / (1 / a + 1 / b + 1 / c)).toFixed(3) + ' µF' },
        { t: 'متسعتان على التوالي (اختصار)', f: 'C<sub>eq</sub> = ' + fr('C<sub>1</sub> C<sub>2</sub>', 'C<sub>1</sub> + C<sub>2</sub>'), c: [['C₁', 'µF', 6], ['C₂', 'µF', 3]], fn: (a, b) => (a * b / (a + b)).toFixed(3) + ' µF' },
        { t: 'الربط على التوازي', f: 'C<sub>eq</sub> = C<sub>1</sub> + C<sub>2</sub> + C<sub>3</sub>', s: '<b>ΔV<sub>T</sub> = ΔV₁ = ΔV₂ = ΔV₃</b> · <b>Q<sub>T</sub> = Q₁ + Q₂ + Q₃</b> · السعة المكافئة أكبر من أكبر سعة', star: 1, c: [['C₁', 'µF', 6], ['C₂', 'µF', 3], ['C₃', 'µF', 2]], fn: (a, b, c) => (a + b + c).toFixed(2) + ' µF' },
        { t: 'n متسعات متساوية', f: 'توالي: C<sub>eq</sub> = ' + fr('C', 'n') + '   توازي: C<sub>eq</sub> = nC', c: [['C', 'µF', 6], ['n', '', 3]], fn: (c, n) => 'توالي ' + (c / n).toFixed(2) + ' · توازي ' + (c * n).toFixed(2) + ' µF' },
    ] },
    { g: 'الطاقة المختزنة في المتسعة', l: [
        { t: 'الطاقة المختزنة في المجال', f: 'PE = ½ Q ΔV = ½ C (ΔV)<sup>2</sup> = ' + fr('Q<sup>2</sup>', '2C'), s: '<b>PE</b> (J جول) تنخزن بالمجال الكهربائي بين الصفيحتين', star: 1, c: [['C', 'µF', 10], ['ΔV', 'V', 20]], fn: (c, v) => (0.5 * c * 1e-6 * v * v * 1000).toFixed(3) + ' mJ' },
        { t: 'الطاقة بعد العازل (البطارية متصلة)', f: 'PE<sub>k</sub> = κ PE', s: 'C تزداد و ΔV ثابت فتزداد الطاقة', c: [['PE', 'mJ', 4], ['κ', '', 3]], fn: (u, k) => (u * k).toFixed(2) + ' mJ' },
        { t: 'الطاقة بعد العازل (البطارية مفصولة)', f: 'PE<sub>k</sub> = ' + fr('PE', 'κ'), s: 'Q ثابتة و C تزداد فتقل الطاقة', c: [['PE', 'mJ', 4], ['κ', '', 3]], fn: (u, k) => (u / k).toFixed(3) + ' mJ' },
    ] },
    { g: 'الشحن والتفريغ', l: [
        { t: 'ثابت الزمن (للاطلاع)', f: 'τ = R C', s: 'الزمن اللي تحتاجه المتسعة حتى توصل ≈ 63% من شحنتها العظمى. تقريباً تكمل شحنها خلال 5τ', c: [['R', 'kΩ', 4], ['C', 'µF', 500]], fn: (r, c) => (r * 1e3 * c * 1e-6).toFixed(3) + ' s' },
        { t: 'التيار لحظة غلق الدائرة', f: 'I<sub>max</sub> = ' + fr('ΔV', 'R'), s: 'أول لحظة المتسعة فارغة فتتصرف كسلك، وبعد ما تشحن تماماً التيار يصير صفر (تتصرف كمفتاح مفتوح)', c: [['ΔV', 'V', 9], ['R', 'kΩ', 4]], fn: (v, r) => (v / r).toFixed(3) + ' mA' },
    ] },
];

const acts = [
    { t: 'نشاط: العوامل المؤثرة في سعة المتسعة ذات الصفيحتين المتوازيتين', tools: 'متسعة ذات صفيحتين متوازيتين قابلة لتغيير المساحة والبعد، لوح عازل، فولطميتر، بطارية', steps: ['اشحن المتسعة بربطها بالبطارية، وبعدين افصل البطارية واربط الفولطميتر بين الصفيحتين.', 'قلل المساحة المتقابلة (زحزح إحدى الصفيحتين): قراءة الفولطميتر تزيد، يعني السعة قلت.', 'رجع المساحة وبعّد الصفيحتين عن بعض: قراءة الفولطميتر تزيد، يعني السعة قلت.', 'دخّل اللوح العازل بين الصفيحتين: قراءة الفولطميتر تقل، يعني السعة زادت.'], res: 'السعة تتناسب طردياً مع المساحة المتقابلة A ومع ثابت العزل κ، وعكسياً مع البعد d: C = κε₀A/d. (الشحنة ثابتة لأن البطارية مفصولة، فـ C = Q/ΔV).', sim: 'cap' },
    { t: 'نشاط: شحن المتسعة', tools: 'متسعة، بطارية، مصباح أو كلفانوميتر، مفتاح، أسلاك', steps: ['اربط المتسعة والمصباح والمفتاح على التوالي مع البطارية.', 'اغلق المفتاح: المصباح يضوي بقوة لحظة الغلق وبعدين يخفت لحد ما ينطفي.', 'لاحظ: فرق جهد المتسعة يزيد لحد ما يساوي فرق جهد البطارية فيتوقف التيار.'], res: 'تيار الشحن يبدأ بأكبر قيمة ويقل للصفر. الصفيحتين تكتسب شحنتين متساويتين بالمقدار ومختلفتين بالنوع.', sim: 'rc' },
    { t: 'نشاط: تفريغ المتسعة', tools: 'متسعة مشحونة، مصباح، مفتاح', steps: ['اربط المتسعة المشحونة مع المصباح وافصل البطارية.', 'اغلق المفتاح: المصباح يضوي لحظياً ويخفت، والتيار عكس اتجاه تيار الشحن.'], res: 'المتسعة المشحونة تخزن طاقة بالمجال الكهربائي وتعطيها عند التفريغ. تطبيقاتها: فلاش الكاميرا، جهاز إنعاش القلب (Defibrillator).', sim: 'rc' },
    { t: 'نشاط: ربط المتسعات على التوالي وعلى التوازي', tools: 'ثلاث متسعات، بطارية، فولطميتر', steps: ['اربط المتسعات على التوالي مع البطارية وقيس فرق الجهد على كل وحدة: مجموعها يساوي فرق جهد البطارية.', 'اربطها على التوازي وقيس فرق الجهد على كل وحدة: كلها تساوي فرق جهد البطارية.'], res: 'بالتوالي الشحنة متساوية والفولطيات تنجمع (C_eq أصغر). بالتوازي الفولطية متساوية والشحنات تنجمع (C_eq أكبر).', sim: 'combo' },
];

const quiz = [
    { q: 'متسعة مشحونة ومفصولة عن البطارية، أُدخل بين صفيحتيها لوح عازل ثابت عزله κ. فرق الجهد بين صفيحتيها:', o: ['يزداد κ مرة', 'يقل κ مرة', 'يبقى ثابتاً'], a: 1, w: 'الشحنة محفوظة (البطارية مفصولة) والسعة تزداد κ مرة، فـ ΔV = Q/C يقل κ مرة.' },
    { q: 'متسعة متصلة بالبطارية، أُدخل بين صفيحتيها عازل. الشحنة المختزنة:', o: ['تزداد κ مرة', 'تقل κ مرة', 'تبقى ثابتة'], a: 0, w: 'ΔV ثابت (البطارية متصلة) والسعة تزداد κ مرة، فـ Q = CΔV تزداد κ مرة.' },
    { q: 'ثلاث متسعات متساوية سعة كل منها 6µF ربطت على التوالي. سعتها المكافئة:', o: ['18 µF', '2 µF', '6 µF'], a: 1, w: '1/C = 3/6 فـ C = 2 µF. بالتوالي السعة المكافئة أصغر من أصغر سعة.' },
    { q: 'متسعتان 4µF و 12µF على التوازي مع بطارية 10V. الشحنة الكلية:', o: ['160 µC', '30 µC', '40 µC'], a: 0, w: 'C = 4 + 12 = 16 µF، Q = CΔV = 16 × 10 = 160 µC.' },
    { q: 'إذا تضاعف البعد بين صفيحتي متسعة (والمساحة والعازل ثابتة) فإن سعتها:', o: ['تتضاعف', 'تقل للنصف', 'تبقى ثابتة'], a: 1, w: 'C = κε₀A/d تتناسب عكسياً مع d.' },
    { q: 'متسعة سعتها 5µF وفرق جهدها 20V. الطاقة المختزنة فيها:', o: ['1 mJ', '0.5 mJ', '50 µJ'], a: 0, w: 'PE = ½CΔV² = ½ × 5×10⁻⁶ × 400 = 1×10⁻³ J = 1 mJ.' },
    { q: 'بالربط على التوالي، أي كمية متساوية لكل المتسعات؟', o: ['فرق الجهد', 'الشحنة', 'الطاقة'], a: 1, w: 'بالتوالي نفس الشحنة تنتقل خلال الفرع الواحد، فـ Q متساوية والفولطيات تنجمع.' },
    { q: 'لحظة غلق دائرة شحن متسعة فارغة، التيار يكون:', o: ['صفر', 'أعظم قيمة', 'نصف قيمته العظمى'], a: 1, w: 'المتسعة الفارغة ما عليها فرق جهد يعاكس البطارية، فيكون التيار بأعظم قيمة ΔV/R ويقل تدريجياً.' },
    { q: 'متسعة مشحونة ومفصولة، أُدخل بينها عازل. طاقتها المختزنة:', o: ['تزداد', 'تقل', 'تبقى ثابتة'], a: 1, w: 'PE = Q²/2C، الشحنة ثابتة والسعة زادت فتقل الطاقة (PE/κ).' },
];

export default {
    sims: [
        { id: 'cap', t: 'المتسعة ذات الصفيحتين 3D', d: 'غيّر المساحة والبعد والفولطية ودخّل عازل، وافصل البطارية حتى تشوف الفرق.', mount: capMount },
        { id: 'combo', t: 'التوالي والتوازي', d: 'اختار طريقة الربط وغيّر السعات، وشوف الشحنة وفرق الجهد على كل متسعة.', mount: comboMount },
        { id: 'rc', t: 'الشحن والتفريغ', d: 'شحن وتفريغ المتسعة خلال مقاومة، ويا منحني فرق الجهد والتيار مع الزمن.', mount: rcMount },
    ],
    laws, acts, quiz,
};
