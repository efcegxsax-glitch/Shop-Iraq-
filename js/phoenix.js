// إطار العنقاء: the moderators' photo frame. A rose-gold ring engraved with curling flames, four rubies, a small crown
// with a big ruby on top, gold points round it like a sun, and two phoenix wings of flame feathers that beat slowly:
// the wing rises and opens like a fan, then strikes down faster and folds, each row a moment behind the one before,
// and every feather licks like a flame on its own clock. Behind it (on the large ones) turning rays and rising sparks.
//
// The page marks a photo with <span class="phx-av" data-phx="lg|md|pd|sm"><img ...></span> (app.phxWrap) and calls
// app.phxFill(root), which loads this file once and builds the frames still missing.
//
// Speed: the ring is a still SVG that is never redrawn; the rays, the ring's glint, the sparks and the gem's star are CSS
// transforms (the graphics chip moves them). The wings are drawn on a canvas: each feather is painted once into a small
// bitmap, and every frame only places those bitmaps (drawImage with a transform), one shared loop for every frame on
// screen, stopped while none is visible or the app is in the background. Animating the feathers inside the SVG instead
// cost a slow phone half its frames.
(function () {
    const CX = 200, CY = 194, PH = 66;   // drawing: viewBox 400 x 300, the photo's centre and radius in it
    const f = (n) => n.toFixed(1);
    let uid = 0;

    // a feather lying along +x from the shoulder: long and narrow, its sharp tip swept up and back like a tongue of flame
    const flame = (L, W) => `M0,0 C${f(L * .3)},${f(-W * .95)} ${f(L * .72)},${f(-W * .7)} ${f(L * 1.06)},${f(-W * 2.1)} C${f(L * .93)},${f(-W * .6)} ${f(L * .82)},${f(W * .55)} ${f(L * .4)},${f(W * .62)} C${f(L * .18)},${f(W * .6)} ${f(L * .05)},${f(W * .3)} 0,0Z`;
    const core = (L, W) => `M${f(L * .2)},${f(W * .1)} C${f(L * .5)},${f(-W * .1)} ${f(L * .78)},${f(-W * .2)} ${f(L * .98)},${f(-W * 1.6)} C${f(L * .8)},${f(-W * .5)} ${f(L * .55)},${f(W * .3)} ${f(L * .2)},${f(W * .1)}Z`;
    const ROWS = [
        { n: 12, a0: -86, a1: 10, len: (t) => 124 + 56 * Math.sin(Math.PI * Math.min(1, t * 1.3)) - 54 * t, w: 9, cls: 'r3' },
        { n: 11, a0: -78, a1: 16, len: (t) => 86 + 26 * Math.sin(Math.PI * t) - 24 * t, w: 9, cls: 'r2' },
        { n: 10, a0: -70, a1: 20, len: (t) => 56 + 10 * Math.sin(Math.PI * t), w: 8.5, cls: 'r1' },
        { n: 8, a0: -58, a1: 20, len: () => 32, w: 8, cls: '' },
    ];
    // every feather: its row k, angle a, length L, width W, fan weight kk (-1 top .. 1 bottom), lick speed and start
    const FEATHERS = [];
    ROWS.forEach((r, k) => {
        for (let i = 0; i < r.n; i++) {
            const t = i / (r.n - 1);
            FEATHERS.push({ k, a: (r.a0 + (r.a1 - r.a0) * t) * Math.PI / 180, L: r.len(t), W: r.w, kk: t * 2 - 1,
                ld: 0.8 + ((i * 37 + k * 13) % 10) / 20, ldl: -((i * 53 + k * 29) % 17) / 10 });
        }
    });
    const STOPS = [['#9E1C10', '#F2541A', '#FFB52E', '#FFF1B8'], ['#B52814', '#F56A1E', '#FFC844', '#FFF6D0'], ['#C93A18', '#FA8A2A', '#FFD86A'], ['#D85020', '#FFB040']];
    // one feather painted into a bitmap at `sc` pixels per drawing unit, with its orange glow; origin = the shoulder end
    const sprites = new Map();
    function sprite(fe, sc) {
        const key = fe.k + ':' + fe.L.toFixed(1) + ':' + sc.toFixed(3);
        let sp = sprites.get(key);
        if (sp) return sp;
        const pad = 8, x0 = -pad, y0 = -fe.W * 2.3 - pad, w = fe.L * 1.1 + pad * 2, h = fe.W * 3.1 + pad * 2;
        const c = document.createElement('canvas');
        c.width = Math.max(1, Math.ceil(w * sc)); c.height = Math.max(1, Math.ceil(h * sc));
        const g = c.getContext('2d');
        g.scale(sc, sc); g.translate(-x0, -y0);
        const gr = g.createLinearGradient(0, 0, fe.L, 0), st = STOPS[fe.k];
        st.forEach((col, i) => gr.addColorStop(i / (st.length - 1), col));
        const p = new Path2D(flame(fe.L, fe.W));
        g.shadowColor = 'rgba(255,110,20,.45)'; g.shadowBlur = 6 * sc;
        g.fillStyle = gr; g.fill(p);
        g.shadowColor = 'transparent';
        g.strokeStyle = 'rgba(140,30,10,.6)'; g.lineWidth = .6; g.lineJoin = 'round'; g.stroke(p);
        g.fillStyle = 'rgba(255,236,170,.45)'; g.fill(new Path2D(core(fe.L, fe.W)));
        sp = { c, x0, y0, w, h };
        sprites.set(key, sp);
        return sp;
    }
    // CSS-like timing: a cubic-bezier easing, and the beat's keyframes (0 -> 58% slow rise, 58% -> 100% faster strike)
    function bez(x1, y1, x2, y2) {
        const A = (a, b) => 1 - 3 * b + 3 * a, B = (a, b) => 3 * b - 6 * a, C = (a) => 3 * a;
        const at = (t, a, b) => ((A(a, b) * t + B(a, b)) * t + C(a)) * t, slope = (t, a, b) => 3 * A(a, b) * t * t + 2 * B(a, b) * t + C(a);
        return (x) => { let t = x; for (let i = 0; i < 6; i++) { const s = slope(t, x1, x2); if (Math.abs(s) < 1e-6) break; t -= (at(t, x1, x2) - x) / s; } return at(Math.min(1, Math.max(0, t)), y1, y2); };
    }
    const UP = bez(.35, 0, .45, 1), DOWN = bez(.55, 0, .25, 1), INOUT = bez(.42, 0, .58, 1), BEAT = 3600;
    // 0 at the bottom of the beat, 1 at its top
    const beat = (ms) => { const p = (((ms % BEAT) + BEAT) % BEAT) / BEAT; return p < .58 ? UP(p / .58) : 1 - DOWN((p - .58) / .42); };
    const lerp = (a, b, t) => a + (b - a) * t, D = Math.PI / 180;
    const ROWAMP = [[6, -8, 300], [4, -5, 200], [2, -3, 100], [0, 0, 0]];

    function draw(F, ms) {
        const g = F.g, sc = F.sc, small = F.small;
        g.setTransform(1, 0, 0, 1, 0, 0);
        g.clearRect(0, 0, F.cv.width, F.cv.height);
        const b = beat(ms);
        const rot = (F.up / D + lerp(13, -17, b) * F.amp) * D, sx = lerp(.95, 1.04, b), sy = lerp(.94, 1.03, b);
        for (const side of [1, -1]) {
            for (const fe of F.list) {
                const ra = ROWAMP[fe.k], rb = ra[2] ? beat(ms + ra[2]) : 0;
                let fan = 0, lx = 1, ly = 1, sk = 0;
                if (!small) {
                    fan = fe.kk * lerp(-5, 9, beat(ms + fe.k * 100)) * D;
                    let q = (ms / 1000 - fe.ldl) / fe.ld; const n = Math.floor(q); q -= n; if (n & 1) q = 1 - q; q = INOUT(q);
                    lx = lerp(.97, 1.04, q); ly = lerp(.9, 1.12, q); sk = Math.tan(lerp(-2, 2, q) * D);
                }
                const sp = sprite(fe, sc);
                g.setTransform(sc, 0, 0, sc, (CX + side * 80) * sc, (CY - 18) * sc);
                if (side < 0) g.scale(-1, 1);
                if (F.ws !== 1) g.scale(F.ws, F.ws);   // compact wings (podium, list rows) shrink toward the shoulder
                g.rotate(rot); g.scale(sx, sy);
                if (ra[2]) g.rotate(lerp(ra[0], ra[1], rb) * D);
                g.rotate(fe.a + fan);
                if (!small) { g.transform(1, sk, 0, 1, 0, 0); g.scale(lx, ly); }
                g.drawImage(sp.c, sp.x0, sp.y0, sp.w, sp.h);
            }
        }
    }
    // one loop for every frame on screen
    const live = new Set();
    let raf = 0;
    const still = matchMedia('(prefers-reduced-motion: reduce)');
    // a weak phone keeps the beat and the rows but not each feather's fan and flicker
    const WEAK = (navigator.hardwareConcurrency || 8) <= 4 || (navigator.deviceMemory || 8) <= 2;
    function tick(now) {
        raf = 0;
        if (document.hidden) return;
        let any = false;
        for (const F of live) { if (F.vis && F.el.isConnected) { draw(F, now); any = true; } else if (!F.el.isConnected) live.delete(F); }
        if (any && !still.matches) raf = requestAnimationFrame(tick);
    }
    const wake = () => { if (!raf) raf = requestAnimationFrame(tick); };
    document.addEventListener('visibilitychange', () => { if (!document.hidden) wake(); });
    const io = 'IntersectionObserver' in window ? new IntersectionObserver((es) => { es.forEach((e) => { const F = e.target._phx; if (F) { F.vis = e.isIntersecting; if (F.vis) wake(); } }); }) : null;
    function sizeCanvas(F) {
        const r = F.cv.getBoundingClientRect(), dpr = Math.min(2, window.devicePixelRatio || 1);
        if (!r.width) return false;
        F.cv.width = Math.round(r.width * dpr); F.cv.height = Math.round(r.height * dpr);
        F.sc = F.cv.width / 400;
        return true;
    }

    function ring(id) {
        const u = (n) => `url(#${id}${n})`;
        let s = '';
        for (let i = 0; i < 32; i++) {   // the sun of gold points
            const a = i * 360 / 32, L = i % 2 ? 98 : 108, w = i % 2 ? 4.5 : 6.5;
            s += `<path d="M${CX - w},${CY - 84} L${CX},${CY - L} L${CX + w},${CY - 84}Z" fill="${u('pt')}" stroke="#5E1A08" stroke-width=".5" transform="rotate(${a} ${CX} ${CY})"/>`;
        }
        s += `<circle cx="${CX}" cy="${CY}" r="78" fill="none" stroke="rgb(0 0 0 / .3)" stroke-width="22" transform="translate(0 2)"/>`;
        s += `<circle cx="${CX}" cy="${CY}" r="76" fill="none" stroke="${u('band')}" stroke-width="20"/>`;
        const fl = 'M-12,6 C-10,-2 -2,-2 0,-8 C2,-2 6,-3 5,4 C9,0 12,2 12,6 M-3,5 C-3,0 1,0 1,-3 C3,1 3,3 2,5';
        for (let i = 0; i < 14; i++) {   // the engraving: curling flames cut into the band (a dark cut over a light lip)
            s += `<g transform="rotate(${f(i * 360 / 14)} ${CX} ${CY}) translate(${CX} ${CY - 76})"><path d="${fl}" fill="none" stroke="rgb(255 214 170 / .7)" stroke-width="1.7" stroke-linecap="round" transform="translate(0 .7)"/><path d="${fl}" fill="none" stroke="#5E1A08" stroke-width="1.35" stroke-linecap="round"/></g>`;
        }
        s += `<circle cx="${CX}" cy="${CY}" r="87" fill="none" stroke="${u('rim')}" stroke-width="3.4"/><circle cx="${CX}" cy="${CY}" r="65.5" fill="none" stroke="${u('rim')}" stroke-width="3.4"/>`;
        for (let i = 0; i < 56; i++) { const a = (i / 56) * Math.PI * 2; s += `<circle cx="${f(CX + Math.cos(a) * 91)}" cy="${f(CY + Math.sin(a) * 91)}" r="1.9" fill="${u('bead')}"/>`; }
        for (const a of [45, 135, 225, 315]) {
            s += `<g transform="rotate(${a} ${CX} ${CY}) translate(${CX} ${CY - 76})"><circle r="6.5" fill="${u('band')}" stroke="#5E1A08" stroke-width=".8"/><path d="M0,-5 L4.3,0 L0,5 L-4.3,0Z" fill="${u('gem')}" stroke="#fff" stroke-opacity=".6" stroke-width=".6"/><circle cx="-1.3" cy="-1.6" r="1" fill="#fff" opacity=".9"/></g>`;
        }
        s += `<g transform="translate(${CX} ${CY - 92})"><path d="M-30,6 C-24,-2 -14,-4 -10,-14 L-5,-4 L0,-22 L5,-4 L10,-14 C14,-4 24,-2 30,6 C14,10 -14,10 -30,6Z" fill="${u('band')}" stroke="#5E1A08" stroke-width="1"/>`
            + `<circle cx="-10" cy="-15" r="2.4" fill="${u('bead')}"/><circle cx="10" cy="-15" r="2.4" fill="${u('bead')}"/>`
            + `<path d="M0,-6 L9,4 L0,16 L-9,4Z" fill="${u('gem')}" stroke="#fff" stroke-opacity=".75" stroke-width=".9"/><path d="M0,-6 L3,4 L0,16 M-9,4 L9,4" stroke="#fff" stroke-opacity=".45" stroke-width=".6" fill="none"/>`
            + '</g>';
        s += `<g transform="translate(${CX} ${CY + 90})"><path d="M-22,-4 C-12,6 12,6 22,-4 L16,8 L22,14 C8,10 -8,10 -22,14 L-16,8Z" fill="${u('band')}" stroke="#5E1A08" stroke-width=".9"/><circle r="4" fill="${u('gem')}" stroke="#fff" stroke-opacity=".8" stroke-width=".8"/></g>`;
        return s;
    }
    const lin = (id, stops, vert) => `<linearGradient id="${id}" x1="0" y1="0" x2="${vert ? 0 : 1}" y2="${vert ? 1 : 0}">${stops.map((c, i) => `<stop offset="${(i / (stops.length - 1)).toFixed(2)}" stop-color="${c}"/>`).join('')}</linearGradient>`;
    function defs(id) {
        return '<defs>' + lin(id + 'band', ['#FFD9B0', '#E98A55', '#A0391A', '#D9774A', '#FFC9A0'], true)
            + `<linearGradient id="${id}rim" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFF1E0"/><stop offset=".33" stop-color="#8E2E10"/><stop offset=".67" stop-color="#F5B07A"/><stop offset="1" stop-color="#7A220A"/></linearGradient>`
            + `<linearGradient id="${id}pt" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="#9E2E10"/><stop offset=".5" stop-color="#F08A3A"/><stop offset="1" stop-color="#FFE0A8"/></linearGradient>`
            + `<radialGradient id="${id}bead" cx=".35" cy=".3" r=".75"><stop offset="0" stop-color="#FFF4E6"/><stop offset=".5" stop-color="#E58A4A"/><stop offset="1" stop-color="#8A2A0A"/></radialGradient>`
            + `<linearGradient id="${id}gem" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFE6E6"/><stop offset=".33" stop-color="#FF5A5A"/><stop offset=".67" stop-color="#C0102A"/><stop offset="1" stop-color="#6E0818"/></linearGradient>`
            + lin(id + 'f1', ['#9E1C10', '#F2541A', '#FFB52E', '#FFF1B8']) + lin(id + 'f2', ['#B52814', '#F56A1E', '#FFC844', '#FFF6D0'])
            + lin(id + 'f3', ['#C93A18', '#FA8A2A', '#FFD86A']) + lin(id + 'f4', ['#D85020', '#FFB040']) + '</defs>';
    }
    // sparks rising round the large frames: [left %, top %, delay s, drift px, round]
    const SPARKS = [[18, 40, 0, -8], [80, 22, -1.2, 6], [26, 62, -2.4, 10, 1], [74, 64, -3.1, -6, 1], [40, 30, -.7, 4, 1], [62, 34, -1.9, -5], [10, 58, -3.4, 8, 1], [90, 52, -.3, -8], [50, 18, -2.7, 0, 1]];

    // how big the wings are against the full frame: the podium's columns and the list rows have no room for full wings
    const WS = { lg: 1, md: 1, pd: .95, sm: .55 };
    // the podium's wings are raised: turned up from the shoulder so they rise above the photo instead of spreading
    // into the next column, with a slightly smaller beat
    const UPR = { pd: -31 * Math.PI / 180 }, AMP = { pd: .55 };
    function build(el) {
        if (!el || el.querySelector(':scope > .phx')) return;
        const size = el.dataset.phx || 'sm', id = 'phx' + (++uid);
        const big = size === 'lg' || size === 'md';
        const art = `<span class="phx" aria-hidden="true">${big ? '<span class="phx-rays"></span>' : ''}<canvas class="phx-cv"></canvas><svg viewBox="0 0 400 300">${defs(id)}`
            + `${ring(id)}</svg><span class="phx-glint"></span><span class="phx-tw"></span>`
            + (size === 'lg' ? SPARKS.map(([x, y, dl, dx, dot]) => `<span class="phx-sp${dot ? ' dot' : ''}" style="left:${x}%;top:${y}%;--dl:${dl}s;--x:${dx}px"></span>`).join('') : '')
            + '</span>';
        el.insertAdjacentHTML('beforeend', art);
        el.classList.add('phx-ready');
        const cv = el.querySelector(':scope > .phx > .phx-cv');
        const F = { el, cv, g: cv.getContext('2d'), small: size === 'sm' || WEAK, list: FEATHERS, vis: true, sc: 1, ws: WS[size] || 1, up: UPR[size] || 0, amp: AMP[size] || 1 };
        el._phx = F;
        const start = () => { if (!sizeCanvas(F)) return false; live.add(F); if (io) io.observe(el); draw(F, performance.now()); wake(); return true; };
        if (!start()) requestAnimationFrame(() => { if (!start()) setTimeout(start, 400); });
        if ('ResizeObserver' in window) new ResizeObserver(() => { if (sizeCanvas(F)) draw(F, performance.now()); }).observe(cv);
    }
    app._phxBuild = (root) => { (root || document).querySelectorAll('.phx-av:not(.phx-ready)').forEach(build); };
    app._PHX_PH = PH;
})();
