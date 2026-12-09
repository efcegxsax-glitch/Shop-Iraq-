// What every physics chapter's simulations share: a stage (3D with three.js, or a 2D canvas), sliders, switches and
// read-outs, in the page's look (css .ph-*). Each returns plain DOM; the chapter wires the physics.
import * as THREE from '../vendor/three.module.min.js';
import { OrbitControls } from '../vendor/OrbitControls.js';

export { THREE };

const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

// the dark rounded box the picture lives in, with a row of live values on top (hud)
export function stage(box, h = 300) {
    const el = document.createElement('div');
    el.className = 'ph-stage';
    el.style.height = h + 'px';
    el.innerHTML = '<div class="ph-hud"></div>';
    box.appendChild(el);
    // called every frame by the animations: the DOM changes only when the text does, a few times a second at most
    let last = 0, prevH = '', timer = 0, want = '';
    const put = () => { timer = 0; last = performance.now(); if (want !== prevH) { prevH = want; el.querySelector('.ph-hud').innerHTML = want; } };
    return { el, hud(items) { want = items.map((x) => `<span>${esc(x)}</span>`).join(''); const now = performance.now(); if (now - last >= 150) put(); else if (!timer) timer = setTimeout(put, 150 - (now - last)); } };
}

// a three.js scene in the stage: lights, a camera the student turns with a finger, and a frame loop
export function scene3d(st, { cam = [5, 3, 6], target = [0, 0, 0], min = 4, max = 16, fov = 40 } = {}) {
    const W = st.el.clientWidth || 340, H = st.el.clientHeight || 300;
    const R = new THREE.WebGLRenderer({ antialias: true, alpha: true });
    R.setPixelRatio(Math.min(2, window.devicePixelRatio || 1));
    R.setSize(W, H);
    st.el.prepend(R.domElement);
    const S = new THREE.Scene();
    const C = new THREE.PerspectiveCamera(fov, W / H, 0.05, 200);
    C.position.set(...cam);
    const ctl = new OrbitControls(C, R.domElement);
    ctl.target.set(...target); ctl.enableDamping = true; ctl.enablePan = false; ctl.minDistance = min; ctl.maxDistance = max;
    S.add(new THREE.HemisphereLight(0xffffff, 0x334155, 1.35));
    const dl = new THREE.DirectionalLight(0xffffff, 1.6); dl.position.set(4, 7, 5); S.add(dl);
    let raf = 0, last = performance.now(), fn = null, alive = true;
    const ro = new ResizeObserver(() => { const w = st.el.clientWidth, h = st.el.clientHeight; if (!w || !h) return; R.setSize(w, h); C.aspect = w / h; C.updateProjectionMatrix(); });
    ro.observe(st.el);
    const tick = (now) => { if (!alive) return; const dt = Math.min(0.05, (now - last) / 1000); last = now; if (fn) fn(dt, now / 1000); ctl.update(); R.render(S, C); raf = requestAnimationFrame(tick); };
    raf = requestAnimationFrame(tick);
    return {
        S, C, R, ctl,
        loop(f) { fn = f; },
        stop() {
            alive = false; cancelAnimationFrame(raf); ro.disconnect(); ctl.dispose();
            S.traverse((o) => { if (o.geometry) o.geometry.dispose(); if (o.material) [].concat(o.material).forEach((m) => m.dispose()); });
            R.dispose(); R.forceContextLoss && R.forceContextLoss();
        },
    };
}

// a 2D canvas filling the stage, drawn in CSS pixels; f(g, W, H, dt, t) every frame
export function canvas2d(st, f) {
    const cv = document.createElement('canvas');
    st.el.prepend(cv);
    const g = cv.getContext('2d');
    let W = 0, H = 0, raf = 0, last = performance.now(), alive = true;
    const fit = () => { const dpr = Math.min(2, window.devicePixelRatio || 1); W = st.el.clientWidth; H = st.el.clientHeight; cv.width = W * dpr; cv.height = H * dpr; g.setTransform(dpr, 0, 0, dpr, 0, 0); g.direction = 'ltr'; };
    fit();
    const ro = new ResizeObserver(fit); ro.observe(st.el);
    const tick = (now) => { if (!alive) return; const dt = Math.min(0.05, (now - last) / 1000); last = now; g.clearRect(0, 0, W, H); f(g, W, H, dt, now / 1000); raf = requestAnimationFrame(tick); };
    raf = requestAnimationFrame(tick);
    return { cv, g, size: () => [W, H], stop() { alive = false; cancelAnimationFrame(raf); ro.disconnect(); } };
}

// sliders: defs = [{ k, t, min, max, step, v, fmt(v) }]; onChange(values, key) after every move
export function sliders(box, defs, onChange) {
    const el = document.createElement('div');
    el.className = 'ph-ctl';
    el.innerHTML = defs.map((d) => `<label class="ph-sl"><span>${esc(d.t)}</span><input type="range" data-k="${d.k}" min="${d.min}" max="${d.max}" step="${d.step}" value="${d.v}"><output data-o="${d.k}" dir="ltr"></output></label>`).join('');
    box.appendChild(el);
    const vals = {};
    const show = () => defs.forEach((d) => { el.querySelector(`[data-o="${d.k}"]`).textContent = d.fmt ? d.fmt(vals[d.k]) : vals[d.k]; });
    defs.forEach((d) => { vals[d.k] = +d.v; });
    el.querySelectorAll('input').forEach((x) => { x.oninput = () => { vals[x.dataset.k] = +x.value; show(); onChange && onChange(vals, x.dataset.k); }; });
    show();
    return {
        el, vals,
        set(k, v) { vals[k] = v; const x = el.querySelector(`[data-k="${k}"]`); if (x) x.value = v; show(); },
        disable(k, off) { const x = el.querySelector(`[data-k="${k}"]`); if (x) x.disabled = !!off; },
        refresh: show,
    };
}

// a row of choices (one is on); onPick(value)
export function choice(box, opts, v, onPick) {
    const el = document.createElement('div');
    el.className = 'ph-sw';
    const draw = () => { el.innerHTML = opts.map(([k, t]) => `<button class="${k === v ? 'on' : ''}" data-k="${k}">${esc(t)}</button>`).join(''); };
    draw();
    el.onclick = (e) => { const b = e.target.closest('button'); if (!b || b.dataset.k === v) return; v = b.dataset.k; draw(); onPick(v); };
    box.appendChild(el);
    return { el, get: () => v, set(k) { v = k; draw(); } };
}

// the read-out cards under a simulation; rows = [[label, value], ...]
export function readouts(box) {
    const el = document.createElement('div');
    el.className = 'ph-out';
    box.appendChild(el);
    // a running animation calls set() every frame: the cards then refresh a few times a second without flashing;
    // after a single change (a slider) the changed cards flash. The last call always shows.
    let prev = {}, shown = 0, called = 0, timer = 0, pending = null, steady = false;
    const apply = () => {
        timer = 0; shown = performance.now();
        const rows = pending;
        el.innerHTML = rows.map(([a, b]) => `<div class="${!steady && prev[a] != null && prev[a] !== b ? 'ch' : ''}"><small>${esc(a)}</small><b dir="ltr">${esc(b)}</b></div>`).join('');
        prev = {}; rows.forEach(([a, b]) => { prev[a] = b; });
    };
    return {
        el,
        set(rows) {
            const now = performance.now();
            steady = now - called < 120; called = now; pending = rows;
            if (now - shown >= 160) apply();
            else if (!timer) timer = setTimeout(apply, 160 - (now - shown));
        },
    };
}

// a short note line under the controls
export function note(box, html) { const el = document.createElement('p'); el.className = 'ph-note2'; el.innerHTML = html; box.appendChild(el); return el; }

// a small line graph: series = [{ c: color, pts: [[x, y], ...] }], in the given box (x right to left is not used: physics graphs read left to right)
export function plot(g, x, y, w, h, { xs = [0, 1], ys = [0, 1], series = [], xl = '', yl = '', grid = '#334155', axis = '#94A3B8' } = {}) {
    g.save();
    g.strokeStyle = grid; g.lineWidth = 1;
    for (let i = 1; i < 4; i++) { const yy = y + h - h * i / 4; g.beginPath(); g.moveTo(x, yy); g.lineTo(x + w, yy); g.stroke(); }
    g.strokeStyle = axis; g.lineWidth = 1.5; g.beginPath(); g.moveTo(x, y); g.lineTo(x, y + h); g.lineTo(x + w, y + h); g.stroke();
    const X = (v) => x + (v - xs[0]) / (xs[1] - xs[0]) * w, Y = (v) => y + h - (v - ys[0]) / (ys[1] - ys[0]) * h;
    series.forEach((s) => { if (!s.pts.length) return; g.strokeStyle = s.c; g.lineWidth = s.w || 2.2; g.beginPath(); s.pts.forEach(([a, b], i) => (i ? g.lineTo(X(a), Y(b)) : g.moveTo(X(a), Y(b)))); g.stroke(); });
    g.fillStyle = axis; g.font = '600 11px system-ui'; g.textAlign = 'right'; g.fillText(xl, x + w, y + h + 14); g.textAlign = 'left'; g.fillText(yl, x + 4, y + 10);
    g.restore();
    return { X, Y };
}
