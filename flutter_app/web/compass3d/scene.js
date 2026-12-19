// بوصلة الدراسة 3D: a real brass pocket compass on an old map of Iraq, that is also the study timer.
// The bezel is the time: it turns to the minutes you pick (each notch of 20 minutes has a star); while you
// study a gold light runs round the dial, and each 20 minutes a star on the bezel lights up (one point).
// The needle is a real compass needle: on phones it follows the real north (the phone's compass), with
// spring and damping like a needle in oil; a small gold mark shows the Qibla from your governorate.
// API: setGoal(min), setTime(elapsedMs, goalMin, got), setQibla(deg), point(), done(), setInset(px), start().
import * as THREE from 'three';
import { RoomEnvironment } from '../js/vendor/RoomEnvironment.js';

const clamp01 = (x) => (x < 0 ? 0 : x > 1 ? 1 : x);
const lerp = (a, b, t) => a + (b - a) * t;
const TAU = Math.PI * 2;
function canvas(w, h) { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; }
function rng(seed) {
    let a = seed >>> 0;
    return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
const AR = (n) => String(n).replace(/[0-9]/g, (d) => '٠١٢٣٤٥٦٧٨٩'[d]);
const FONT = 'system-ui,"Segoe UI",Tahoma,sans-serif';

// ---------- textures drawn here ----------
// the dial: deep blue enamel with a fine guilloché, a compass rose, degrees and the Arabic cardinal letters
function dialCanvas(n = 1024) {
    const c = canvas(n, n), x = c.getContext('2d'), m = n / 2;
    const g = x.createRadialGradient(m, m * 0.85, n * 0.05, m, m, m);
    g.addColorStop(0, '#1d3557'); g.addColorStop(0.7, '#122640'); g.addColorStop(1, '#0a1626');
    x.fillStyle = g; x.fillRect(0, 0, n, n);
    // guilloché: fine concentric waves
    x.globalAlpha = 0.07; x.strokeStyle = '#9ec5ff'; x.lineWidth = 1;
    for (let r = n * 0.06; r < m * 0.7; r += n * 0.006) {
        x.beginPath();
        for (let a = 0; a <= TAU + 0.01; a += 0.02) { const rr = r + Math.sin(a * 24) * n * 0.002; const px = m + Math.cos(a) * rr, py = m + Math.sin(a) * rr; a ? x.lineTo(px, py) : x.moveTo(px, py); }
        x.stroke();
    }
    x.globalAlpha = 1;
    // degree ring
    x.strokeStyle = '#e9dcc0'; x.fillStyle = '#e9dcc0';
    for (let d = 0; d < 360; d += 2) {
        const a = (d - 90) * Math.PI / 180, l = d % 30 === 0 ? 0.075 : d % 10 === 0 ? 0.05 : 0.028;
        x.lineWidth = d % 30 === 0 ? 3 : d % 10 === 0 ? 2 : 1.2;
        x.beginPath(); x.moveTo(m + Math.cos(a) * m * 0.835, m + Math.sin(a) * m * 0.835); x.lineTo(m + Math.cos(a) * m * (0.835 - l), m + Math.sin(a) * m * (0.835 - l)); x.stroke();
    }
    x.font = `600 ${n * 0.026}px ${FONT}`; x.textAlign = 'center'; x.textBaseline = 'middle';
    for (let d = 30; d < 360; d += 30) {
        if (d % 90 === 0) continue;
        const a = (d - 90) * Math.PI / 180; x.save(); x.translate(m + Math.cos(a) * m * 0.69, m + Math.sin(a) * m * 0.69); x.rotate(a + Math.PI / 2); x.fillText(AR(d), 0, 0); x.restore();
    }
    // compass rose: 16 points, two-tone like engraved metal
    const pt = (a, len, w, c1, c2) => {
        const ca = Math.cos(a), sa = Math.sin(a), px = -sa, py = ca;
        x.fillStyle = c1; x.beginPath(); x.moveTo(m, m); x.lineTo(m + ca * len + 0, m + sa * len); x.lineTo(m + px * w, m + py * w); x.closePath(); x.fill();
        x.fillStyle = c2; x.beginPath(); x.moveTo(m, m); x.lineTo(m + ca * len, m + sa * len); x.lineTo(m - px * w, m - py * w); x.closePath(); x.fill();
    };
    for (let i = 0; i < 16; i++) { if (i % 2 === 0) continue; pt(i * TAU / 16 - Math.PI / 2, m * 0.34, m * 0.03, '#6e7f96', '#41526b'); }
    for (let i = 0; i < 8; i += 2) pt(i * TAU / 8 + TAU / 16 * 2 - Math.PI / 2 + TAU / 8 - TAU / 8, 0, 0, '#000', '#000');
    for (let i = 1; i < 8; i += 2) pt(i * TAU / 8 - Math.PI / 2, m * 0.4, m * 0.048, '#b9c3d2', '#7c8aa0');
    for (let i = 0; i < 4; i++) pt(i * TAU / 4 - Math.PI / 2, m * 0.52, m * 0.07, '#efe3c6', '#b39a6a');
    x.fillStyle = '#d2b877'; x.beginPath(); x.arc(m, m, m * 0.05, 0, TAU); x.fill();
    // ش ق ج غ (north, east, south, west)
    x.font = `800 ${n * 0.068}px ${FONT}`;
    [['ش', 0, '#ff6b5b'], ['ق', 90, '#efe3c6'], ['ج', 180, '#efe3c6'], ['غ', 270, '#efe3c6']].forEach(([t, d, col]) => {
        const a = (d - 90) * Math.PI / 180; x.save(); x.translate(m + Math.cos(a) * m * 0.6, m + Math.sin(a) * m * 0.6); x.rotate(a + Math.PI / 2); x.fillStyle = col; x.fillText(t, 0, 0); x.restore();
    });
    // a maker's line
    x.font = `600 ${n * 0.022}px ${FONT}`; x.fillStyle = 'rgba(233,220,192,.55)'; x.fillText('أكاديمي · بغداد', m, m + m * 0.2);
    return c;
}

// the bezel's face: minutes 0..120 engraved, a star socket at each 20
function bezelCanvas(n = 1024) {
    const c = canvas(n, n), x = c.getContext('2d'), m = n / 2;
    x.fillStyle = '#000'; x.fillRect(0, 0, n, n); // r: engraving depth, g: star sockets
    x.strokeStyle = '#f00'; x.fillStyle = '#f00'; x.textAlign = 'center'; x.textBaseline = 'middle';
    const R0 = m * 0.80, R1 = m * 0.98;
    for (let i = 0; i < 120; i++) {
        const a = (i / 120) * TAU - Math.PI / 2, big = i % 10 === 0;
        x.lineWidth = big ? 4 : 2;
        x.beginPath(); x.moveTo(m + Math.cos(a) * R1 * 0.985, m + Math.sin(a) * R1 * 0.985); x.lineTo(m + Math.cos(a) * (R1 - (big ? 0.07 : 0.035) * m), m + Math.sin(a) * (R1 - (big ? 0.07 : 0.035) * m)); x.stroke();
    }
    x.font = `800 ${n * 0.04}px ${FONT}`;
    for (let i = 10; i < 120; i += 10) {
        if (i % 20 === 0) continue;
        const a = (i / 120) * TAU - Math.PI / 2; x.save(); x.translate(m + Math.cos(a) * (R0 + m * 0.045), m + Math.sin(a) * (R0 + m * 0.045)); x.rotate(a + Math.PI / 2); x.fillText(AR(i), 0, 0); x.restore();
    }
    // star sockets every 20 minutes (and the zero mark is a triangle)
    for (let k = 0; k < 6; k++) {
        const a = (k / 6) * TAU - Math.PI / 2, cx = m + Math.cos(a) * (R0 + m * 0.05), cy = m + Math.sin(a) * (R0 + m * 0.05);
        x.save(); x.translate(cx, cy); x.rotate(a + Math.PI / 2);
        x.fillStyle = '#ff0';
        star(x, 0, 0, m * 0.045, m * 0.02); x.fill();
        x.restore();
    }
    return c;
}
function star(x, cx, cy, R, r) {
    x.beginPath();
    for (let i = 0; i < 10; i++) { const a = i * Math.PI / 5 - Math.PI / 2, rr = i % 2 ? r : R; i ? x.lineTo(cx + Math.cos(a) * rr, cy + Math.sin(a) * rr) : x.moveTo(cx + Math.cos(a) * rr, cy + Math.sin(a) * rr); }
    x.closePath();
}

// an old paper map of Iraq on the desk: parchment, the country's outline, rivers, a few city names
function mapCanvas(geo, n = 2048) {
    const c = canvas(n, n), x = c.getContext('2d'), r = rng(7);
    const g = x.createRadialGradient(n / 2, n / 2, n * 0.1, n / 2, n / 2, n * 0.75);
    g.addColorStop(0, '#d2bb88'); g.addColorStop(0.7, '#b39461'); g.addColorStop(1, '#6e5330');
    x.fillStyle = g; x.fillRect(0, 0, n, n);
    // paper fibres and stains
    for (let i = 0; i < 9000; i++) { x.fillStyle = `rgba(${90 + r() * 60},${60 + r() * 40},${20 + r() * 30},${r() * 0.05})`; x.fillRect(r() * n, r() * n, 1 + r(), 1 + r()); }
    for (let i = 0; i < 14; i++) { const sx = r() * n, sy = r() * n, sr = n * (0.03 + r() * 0.1); const sg = x.createRadialGradient(sx, sy, 0, sx, sy, sr); sg.addColorStop(0, 'rgba(120,80,30,0.08)'); sg.addColorStop(1, 'rgba(120,80,30,0)'); x.fillStyle = sg; x.fillRect(sx - sr, sy - sr, sr * 2, sr * 2); }
    // folds
    x.strokeStyle = 'rgba(80,55,25,0.12)'; x.lineWidth = 3;
    for (const f of [n / 3, (2 * n) / 3]) { x.beginPath(); x.moveTo(f, 0); x.lineTo(f, n); x.stroke(); x.beginPath(); x.moveTo(0, f); x.lineTo(n, f); x.stroke(); }
    if (geo) {
        const b = geo.b, s = n / ((b[1] - b[0]) * 100) * 0.9, ox = n * 0.05, oy = n * 0.05;
        const P = (gx, gy) => [ox + gx * s, n - oy - gy * s * 1.0];
        const path = (a, close) => { x.beginPath(); for (let i = 0; i < a.length; i += 2) { const [X, Y] = P(a[i], a[i + 1]); i ? x.lineTo(X, Y) : x.moveTo(X, Y); } if (close) x.closePath(); };
        x.lineJoin = x.lineCap = 'round';
        for (const ring of (Array.isArray(geo.iq[0]) ? geo.iq : [geo.iq])) {
            path(ring, true); x.fillStyle = 'rgba(160,120,60,0.18)'; x.fill();
            x.strokeStyle = 'rgba(90,50,20,0.7)'; x.lineWidth = 5; x.stroke();
        }
        x.strokeStyle = 'rgba(90,50,20,0.25)'; x.lineWidth = 1.6; x.setLineDash([8, 7]);
        for (const gv of Object.values(geo.g)) for (const ring of gv.r) { path(ring, true); x.stroke(); }
        x.setLineDash([]);
        x.strokeStyle = 'rgba(40,80,110,0.55)';
        for (const rv of geo.rv) { x.lineWidth = /Tigris|Euphrates|Firat|Furat|Dicle|Shatt/.test(rv.n) ? 4 : 2; path(rv.p); x.stroke(); }
        x.fillStyle = 'rgba(70,40,15,0.75)'; x.font = `700 ${n * 0.018}px ${FONT}`; x.textAlign = 'center';
        for (const [name, gv] of Object.entries(geo.g)) { const [X, Y] = P(gv.c[0], gv.c[1]); x.beginPath(); x.arc(X, Y, 5, 0, TAU); x.fill(); x.fillText(name, X, Y - 12); }
    }
    // a little wind rose in the corner, like old charts
    x.save(); x.translate(n * 0.86, n * 0.14); x.strokeStyle = 'rgba(90,50,20,0.5)'; x.lineWidth = 2;
    for (let i = 0; i < 16; i++) { const a = i * TAU / 16; x.beginPath(); x.moveTo(0, 0); x.lineTo(Math.cos(a) * n * (i % 2 ? 0.04 : 0.08), Math.sin(a) * n * (i % 2 ? 0.04 : 0.08)); x.stroke(); }
    x.restore();
    return c;
}

// wood grain for the desk
function woodCanvas(n = 1024) {
    const c = canvas(n, n), x = c.getContext('2d'), r = rng(3);
    x.fillStyle = '#3b2314'; x.fillRect(0, 0, n, n);
    for (let y = 0; y < n; y += 1) {
        const v = Math.sin(y * 0.05 + Math.sin(y * 0.011) * 4) * 0.5 + 0.5;
        x.fillStyle = `rgba(${90 + v * 50},${50 + v * 30},${25 + v * 15},0.35)`; x.fillRect(0, y, n, 1);
    }
    for (let i = 0; i < 260; i++) { x.strokeStyle = `rgba(20,10,5,${0.05 + r() * 0.12})`; x.lineWidth = 1 + r() * 2; const y = r() * n; x.beginPath(); x.moveTo(0, y); for (let X = 0; X <= n; X += 32) x.lineTo(X, y + Math.sin(X * 0.01 + i) * 6); x.stroke(); }
    return c;
}

export class Compass {
    constructor(el) {
        this.el = el;
        const R = this.renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
        this.dpr = Math.min(window.devicePixelRatio || 1, 2);
        R.setPixelRatio(this.dpr);
        R.toneMapping = THREE.ACESFilmicToneMapping; R.toneMappingExposure = 0.72;
        R.outputColorSpace = THREE.SRGBColorSpace;
        R.shadowMap.enabled = true; R.shadowMap.type = THREE.PCFSoftShadowMap;
        el.appendChild(R.domElement);
        this.scene = new THREE.Scene();
        this.camera = new THREE.PerspectiveCamera(30, 1, 0.1, 60);
        this.clock = new THREE.Clock();
        this.time = 0;
        this.goal = 60; this.elapsed = 0; this.got = 0; this.inset = 0;
        this.bezelA = 0; this.bezelV = 0;
        this.needle = { a: 0.6, v: 0, target: 0 };
        this.heading = null; this.qibla = 200;
        this.tilt = { x: 0, y: 0, tx: 0, ty: 0 };
        this.flashes = [];
        this.ready = this._build();
    }

    async _build() {
        let geo = null;
        try { geo = await (await fetch(new URL('../forest3d/assets/iraq_geo.json', import.meta.url))).json(); } catch (e) {}
        const pm = new THREE.PMREMGenerator(this.renderer);
        this.scene.environment = pm.fromScene(new RoomEnvironment(), 0.03).texture;
        this.scene.environmentIntensity = 0.55;
        this.scene.background = new THREE.Color(0x120a05);
        this._desk(geo);
        this._compass();
        this._lights();
        this._resize();
        new ResizeObserver(() => this._resize()).observe(this.el);
        this._sensors();
    }

    _lights() {
        const key = this.key = new THREE.DirectionalLight(0xffe2b8, 2.1);
        key.position.set(-2.2, 4.5, 1.6); key.castShadow = true;
        key.shadow.mapSize.set(1024, 1024); key.shadow.radius = 6; key.shadow.bias = -0.0004;
        const sc = key.shadow.camera; sc.left = sc.bottom = -2.2; sc.right = sc.top = 2.2; sc.near = 1; sc.far = 10;
        this.scene.add(key);
        this.scene.add(new THREE.HemisphereLight(0xfff1dc, 0x2a1a0c, 0.35));
        // a warm desk-lamp pool of light
        const lamp = new THREE.SpotLight(0xffc47a, 9, 9, 0.6, 0.8, 1.6);
        lamp.position.set(1.8, 3.6, -1.2); lamp.target.position.set(0, 0, 0);
        this.scene.add(lamp, lamp.target);
    }

    _desk(geo) {
        const wood = new THREE.CanvasTexture(woodCanvas()); wood.colorSpace = THREE.SRGBColorSpace; wood.wrapS = wood.wrapT = THREE.RepeatWrapping; wood.repeat.set(2, 2);
        const desk = new THREE.Mesh(new THREE.PlaneGeometry(14, 14).rotateX(-Math.PI / 2), new THREE.MeshStandardMaterial({ map: wood, roughness: 0.55, metalness: 0 }));
        desk.receiveShadow = true; this.scene.add(desk);
        this.mapC = mapCanvas(geo); const mapT = new THREE.CanvasTexture(this.mapC); mapT.colorSpace = THREE.SRGBColorSpace; mapT.anisotropy = 8;
        // the map lies a bit crooked, its edges curl up a little
        const mg = new THREE.PlaneGeometry(4.2, 4.2, 40, 40).rotateX(-Math.PI / 2);
        const p = mg.attributes.position;
        for (let i = 0; i < p.count; i++) { const X = p.getX(i), Z = p.getZ(i), e = Math.max(Math.abs(X), Math.abs(Z)) / 2.1; p.setY(i, 0.004 + Math.pow(Math.max(0, e - 0.82) / 0.18, 2) * 0.05 + Math.sin(X * 2.3) * 0.004); }
        mg.computeVertexNormals();
        const map = new THREE.Mesh(mg, new THREE.MeshStandardMaterial({ map: mapT, roughness: 0.85, metalness: 0 }));
        map.rotation.y = 0.12; map.position.set(0.15, 0, -0.1); map.receiveShadow = true;
        this.scene.add(map);
    }

    _compass() {
        const brass = new THREE.MeshPhysicalMaterial({ color: 0xc9a465, metalness: 1, roughness: 0.27, clearcoat: 0.4, clearcoatRoughness: 0.25 });
        const darkBrass = new THREE.MeshPhysicalMaterial({ color: 0x8a6a3a, metalness: 1, roughness: 0.38 });
        const G = this.group = new THREE.Group(); this.scene.add(G);
        // the case: a lathe profile (base, wall, rim lip)
        const prof = [[0, 0], [0.98, 0], [1.04, 0.02], [1.07, 0.07], [1.07, 0.2], [1.045, 0.235], [0.99, 0.24], [0.98, 0.15], [0, 0.15]].map(([r, y]) => new THREE.Vector2(r, y));
        const caseM = new THREE.Mesh(new THREE.LatheGeometry(prof, 128), brass);
        caseM.castShadow = true; caseM.receiveShadow = true; G.add(caseM);
        // the bail at north, as on a pocket compass
        const bail = new THREE.Mesh(new THREE.TorusGeometry(0.16, 0.028, 16, 48), brass);
        bail.position.set(0, 0.12, -1.2); bail.rotation.x = Math.PI / 2 - 0.25; bail.castShadow = true; G.add(bail);
        const crown = new THREE.Mesh(new THREE.CylinderGeometry(0.07, 0.07, 0.12, 32).rotateX(Math.PI / 2), brass);
        crown.position.set(0, 0.12, -1.09); crown.castShadow = true; G.add(crown);
        // the dial
        const dt = new THREE.CanvasTexture(dialCanvas()); dt.colorSpace = THREE.SRGBColorSpace; dt.anisotropy = 8;
        this.dialU = { uP: { value: 0 }, uTime: { value: 0 }, uGlow: { value: 0 } };
        const dialMat = new THREE.MeshPhysicalMaterial({ map: dt, roughness: 0.4, metalness: 0.05, clearcoat: 0.6, clearcoatRoughness: 0.12 });
        dialMat.onBeforeCompile = (sh) => {
            Object.assign(sh.uniforms, this.dialU);
            sh.fragmentShader = 'uniform float uP; uniform float uTime; uniform float uGlow;\n' + sh.fragmentShader.replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
              vec2 q = vMapUv - 0.5; float rr = length(q) * 2.0;
              float ang = atan(q.x, q.y); ang = ang < 0.0 ? ang + 6.2831853 : ang; float f = ang / 6.2831853;
              // the time light: a gold band round the dial, lit as far as you've come, with a bright head
              float band = smoothstep(0.9, 0.912, rr) * (1.0 - smoothstep(0.958, 0.966, rr));
              float lit = step(f, uP);
              float head = exp(-pow((f - uP) * 60.0, 2.0));
              float shimmer = 0.85 + 0.15 * sin(f * 90.0 - uTime * 3.0);
              totalEmissiveRadiance += vec3(1.0, 0.62, 0.18) * band * (lit * 2.6 * shimmer + head * 6.0);
              totalEmissiveRadiance += vec3(1.0, 0.8, 0.45) * uGlow * smoothstep(0.6, 0.0, rr) * 0.4;`);
        };
        const dial = new THREE.Mesh(new THREE.CircleGeometry(0.98, 128).rotateX(-Math.PI / 2), dialMat);
        dial.position.y = 0.196; dial.receiveShadow = true; G.add(dial);
        // the time light: a gold glow running round the dial as far as you've come, with a bright head
        const tl = new THREE.Mesh(new THREE.RingGeometry(0.825, 0.875, 256, 1).rotateX(-Math.PI / 2), new THREE.ShaderMaterial({
            uniforms: this.dialU, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
            vertexShader: 'varying vec2 vP; void main(){ vP = position.xz; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
            fragmentShader: `uniform float uP; uniform float uTime; varying vec2 vP;
              void main(){ float r = length(vP); float ang = atan(vP.x, -vP.y); ang = ang < 0.0 ? ang + 6.2831853 : ang; float f = ang / 6.2831853;
                float w = smoothstep(0.825, 0.835, r) * (1.0 - smoothstep(0.865, 0.875, r));
                float core = exp(-pow((r - 0.85) * 90.0, 2.0));
                float lit = smoothstep(uP + 0.002, uP - 0.002, f) * step(0.0005, uP);
                float head = exp(-pow((f - uP) * 90.0, 2.0)) * step(0.0005, uP);
                float sh = 0.8 + 0.2 * sin(f * 140.0 - uTime * 4.0);
                vec3 c = vec3(1.0, 0.68, 0.25) * (w * 0.35 + core) * lit * sh + vec3(1.0, 0.9, 0.6) * head * (w + core * 2.0) * 1.6;
                gl_FragColor = vec4(c, max(c.r, max(c.g, c.b))); }`,
        }));
        tl.position.y = 0.2; tl.renderOrder = 2; G.add(tl);
        // the time light band sits under a thin brass ring
        const chapter = new THREE.Mesh(new THREE.RingGeometry(0.968, 0.99, 128).rotateX(-Math.PI / 2), darkBrass);
        chapter.position.y = 0.197; G.add(chapter);
        // the bezel: knurled edge, engraved face, star sockets that light up
        const BZ = this.bezel = new THREE.Group(); BZ.position.y = 0.24; G.add(BZ);
        const kn = new THREE.CylinderGeometry(1.1, 1.1, 0.08, 360, 1, true), kp = kn.attributes.position;
        for (let i = 0; i < kp.count; i++) { const x = kp.getX(i), z = kp.getZ(i), a = Math.atan2(z, x), k = 1 + Math.pow(Math.abs(Math.sin(a * 90)), 0.6) * 0.012; kp.setX(i, x * k); kp.setZ(i, z * k); }
        kn.computeVertexNormals();
        const knM = new THREE.Mesh(kn, brass); knM.position.y = 0.0; knM.castShadow = true; BZ.add(knM);
        const bt = new THREE.CanvasTexture(bezelCanvas()); bt.anisotropy = 8;
        this.bezelU = { uStars: { value: 0 }, uGot: { value: 0 }, uTime: { value: 0 }, uPulse: { value: 0 } };
        const bm = new THREE.MeshPhysicalMaterial({ color: 0xc09a5c, metalness: 1, roughness: 0.3, clearcoat: 0.3 });
        bm.onBeforeCompile = (sh) => {
            Object.assign(sh.uniforms, this.bezelU);
            sh.uniforms.uEng = { value: bt };
            sh.vertexShader = 'varying vec2 vBz;\n' + sh.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\n vBz = position.xz / 2.2 + 0.5;');
            sh.fragmentShader = 'uniform sampler2D uEng; uniform float uStars; uniform float uGot; uniform float uTime; uniform float uPulse; varying vec2 vBz;\n' + sh.fragmentShader
                .replace('#include <map_fragment>', `#include <map_fragment>
                  vec4 en = texture2D(uEng, vec2(vBz.x, 1.0 - vBz.y));
                  diffuseColor.rgb *= 1.0 - en.r * 0.82;`)
                .replace('#include <roughnessmap_fragment>', '#include <roughnessmap_fragment>\n roughnessFactor = mix(roughnessFactor, 0.75, en.r);')
                .replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>
                  vec2 q = vBz - 0.5; float ang = atan(q.x, -q.y); ang = ang < 0.0 ? ang + 6.2831853 : ang;
                  float k = mod(floor(ang / 6.2831853 * 6.0 + 0.5), 6.0); k = k < 0.5 ? 6.0 : k;
                  float isStar = en.g;
                  float lit = step(k, uGot) * isStar;
                  float inSession = step(k, uStars) * isStar;
                  totalEmissiveRadiance += vec3(1.0, 0.75, 0.25) * lit * (1.6 + uPulse * 3.0 * step(uGot - 0.5, k));
                  totalEmissiveRadiance += vec3(0.6, 0.5, 0.35) * inSession * (1.0 - lit) * (0.25 + 0.1 * sin(uTime * 2.0 + k));
                  diffuseColor.rgb = mix(diffuseColor.rgb, vec3(0.12, 0.09, 0.05), en.g * (1.0 - lit) * 0.6 * (1.0 - step(0.5, k) * 0.0));`);
        };
        const face = new THREE.Mesh(new THREE.RingGeometry(0.88, 1.1, 180, 1).rotateX(-Math.PI / 2), bm);
        face.position.y = 0.04; face.receiveShadow = true; BZ.add(face);
        // the goal: a red enamel pointer on the bezel at the minute you chose
        const gm = this.goalMark = new THREE.Group(); BZ.add(gm);
        const tri = new THREE.Shape(); tri.moveTo(0, -0.05); tri.lineTo(0.045, 0.04); tri.lineTo(-0.045, 0.04); tri.closePath();
        const gmm = new THREE.Mesh(new THREE.ExtrudeGeometry(tri, { depth: 0.012, bevelEnabled: true, bevelSize: 0.006, bevelThickness: 0.004, bevelSegments: 2 }).rotateX(-Math.PI / 2), new THREE.MeshPhysicalMaterial({ color: 0xd0261c, roughness: 0.2, clearcoat: 1, emissive: 0x400000 }));
        gmm.position.set(0, 0.045, -0.99); gmm.castShadow = true; gm.add(gmm);
        const lip = new THREE.Mesh(new THREE.CylinderGeometry(0.88, 0.88, 0.05, 128, 1, true), darkBrass); lip.position.y = 0.015; BZ.add(lip);
        // the needle: a long diamond, red to the north and blued steel to the south, on a jewel
        const nd = this.needleObj = new THREE.Group(); nd.position.y = 0.235; G.add(nd);
        const half = (len, w, mat) => {
            const s = new THREE.Shape(); s.moveTo(0, 0); s.lineTo(w, 0); s.lineTo(0, len); s.lineTo(-w, 0); s.closePath();
            const g = new THREE.ExtrudeGeometry(s, { depth: 0.012, bevelEnabled: true, bevelThickness: 0.006, bevelSize: 0.008, bevelSegments: 2 });
            g.rotateX(-Math.PI / 2); g.translate(0, 0, 0);
            const m = new THREE.Mesh(g, mat); m.castShadow = true; return m;
        };
        const red = new THREE.MeshPhysicalMaterial({ color: 0xc8231c, metalness: 0.3, roughness: 0.25, clearcoat: 1 });
        const steel = new THREE.MeshPhysicalMaterial({ color: 0x9fb0c6, metalness: 1, roughness: 0.2 });
        const n1 = half(0.72, 0.07, red); nd.add(n1);
        const n2 = half(0.62, 0.07, steel); n2.rotation.y = Math.PI; nd.add(n2);
        // a luminous dot near the tip, for the dark
        const lum = new THREE.Mesh(new THREE.CircleGeometry(0.018, 24).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0xfff4c0 })); lum.position.set(0, 0.022, -0.58); nd.add(lum);
        const jewel = new THREE.Mesh(new THREE.SphereGeometry(0.05, 32, 16, 0, TAU, 0, Math.PI / 2), brass); jewel.position.y = 0.235; G.add(jewel);
        const ruby = new THREE.Mesh(new THREE.SphereGeometry(0.022, 24, 12), new THREE.MeshPhysicalMaterial({ color: 0x8a0f2a, roughness: 0.05, metalness: 0, clearcoat: 1, transmission: 0 })); ruby.position.y = 0.28; G.add(ruby);
        // the Qibla mark: a small gold crescent riding the dial edge
        const qm = this.qiblaObj = new THREE.Group(); qm.position.y = 0.2; G.add(qm);
        const cr = new THREE.Mesh(new THREE.RingGeometry(0.03, 0.045, 32, 1, 0.6, Math.PI * 1.6).rotateX(-Math.PI / 2), new THREE.MeshStandardMaterial({ color: 0xffd27a, emissive: 0x7a5410, metalness: 0.8, roughness: 0.3 }));
        cr.position.z = -0.77; qm.add(cr);
        const idx = new THREE.Mesh(new THREE.ConeGeometry(0.035, 0.07, 3).rotateX(Math.PI / 2), brass);
        idx.position.set(0, 0.3, -1.14); idx.rotation.z = Math.PI; G.add(idx);
        // the lubber line: a fixed hair line on the glass, to read the bearing
        const lub = new THREE.Mesh(new THREE.PlaneGeometry(0.006, 0.16).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ color: 0xffd9a0 }));
        lub.position.set(0, 0.272, -0.86); G.add(lub);
        // the glass: a shallow dome that catches the room
        const gl = new THREE.SphereGeometry(3.2, 96, 16, 0, TAU, 0, 0.31);
        gl.translate(0, -3.2 * Math.cos(0.31), 0);
        const glass = this.glass = new THREE.Mesh(gl, new THREE.MeshPhysicalMaterial({ color: 0xffffff, metalness: 0, roughness: 0.02, transparent: true, opacity: 0.12, clearcoat: 1, clearcoatRoughness: 0, envMapIntensity: 1.6, depthWrite: false }));
        glass.position.y = 0.27; glass.renderOrder = 3; G.add(glass);
        // the window's reflection on the glass: a soft curved streak
        const hc = canvas(256, 256), hx = hc.getContext('2d');
        const hg = hx.createLinearGradient(0, 0, 256, 256); hg.addColorStop(0.25, 'rgba(255,255,255,0)'); hg.addColorStop(0.42, 'rgba(255,250,240,0.55)'); hg.addColorStop(0.5, 'rgba(255,250,240,0.12)'); hg.addColorStop(0.56, 'rgba(255,250,240,0.35)'); hg.addColorStop(0.7, 'rgba(255,255,255,0)');
        hx.fillStyle = hg; hx.beginPath(); hx.arc(128, 128, 126, 0, TAU); hx.fill();
        const hm = new THREE.Mesh(new THREE.CircleGeometry(0.9, 64).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(hc), transparent: true, depthWrite: false, opacity: 0.55, blending: THREE.AdditiveBlending }));
        hm.position.y = 0.285; hm.renderOrder = 4; G.add(hm);
        // sparks that fly up from a star when a point is earned
        const N = 90, sd = new Float32Array(N * 4);
        for (let i = 0; i < N * 4; i++) sd[i] = Math.random();
        const sg = new THREE.BufferGeometry(); sg.setAttribute('position', new THREE.BufferAttribute(new Float32Array(N * 3), 3)); sg.setAttribute('aR', new THREE.BufferAttribute(sd, 4));
        const glowC = canvas(64, 64), gx = glowC.getContext('2d'), gg = gx.createRadialGradient(32, 32, 0, 32, 32, 32);
        gg.addColorStop(0, 'rgba(255,255,255,1)'); gg.addColorStop(0.3, 'rgba(255,230,170,.6)'); gg.addColorStop(1, 'rgba(255,200,120,0)'); gx.fillStyle = gg; gx.fillRect(0, 0, 64, 64);
        this.sparkU = { uT: { value: -10 }, uTime: { value: 0 }, uMap: { value: new THREE.CanvasTexture(glowC) }, uPx: { value: 1 } };
        this.sparks = new THREE.Points(sg, new THREE.ShaderMaterial({
            uniforms: this.sparkU, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
            vertexShader: `attribute vec4 aR; uniform float uT; uniform float uTime; uniform float uPx; varying float vA;
              void main(){ float t = clamp((uTime - uT) / (1.0 + aR.w), 0.0, 1.0); float a = aR.x * 6.2831; float s = 0.15 + aR.y * 0.5;
                vec3 p = vec3(cos(a) * s * t, (0.9 * t - 0.6 * t * t) * (0.5 + aR.z), sin(a) * s * t);
                vA = (1.0 - t) * step(0.0, uTime - uT) * step(uTime - uT, 3.0);
                vec4 mv = modelViewMatrix * vec4(p, 1.0); gl_PointSize = (4.0 + aR.z * 8.0) * uPx / -mv.z; gl_Position = projectionMatrix * mv; }`,
            fragmentShader: 'uniform sampler2D uMap; varying float vA; void main(){ float a = texture2D(uMap, gl_PointCoord).a * vA; gl_FragColor = vec4(vec3(1.0, 0.82, 0.45) * a, a); }',
        }));
        this.sparks.frustumCulled = false; this.sparks.renderOrder = 4; G.add(this.sparks);
    }

    // the phone's compass and tilt (where there are any)
    _sensors() {
        const on = (e) => {
            if (e.absolute || e.webkitCompassHeading != null) {
                const h = e.webkitCompassHeading != null ? e.webkitCompassHeading : 360 - (e.alpha || 0);
                this.heading = h;
            }
            if (e.beta != null) { this.tilt.tx = clamp01((e.beta - 10) / 60) * 0.25 - 0.08; this.tilt.ty = Math.max(-0.2, Math.min(0.2, (e.gamma || 0) / 90 * 0.4)); }
        };
        addEventListener('deviceorientationabsolute', on);
        addEventListener('deviceorientation', on);
        // before a session the bezel turns under the finger to choose the minutes (a notch = 20)
        const el = this.renderer.domElement; let drag = null;
        const angle = (e) => {
            const v = new THREE.Vector3(0, 0.25, 0).applyMatrix4(this.group.matrixWorld).project(this.camera), b = el.getBoundingClientRect();
            const cx = (v.x + 1) / 2 * b.width + b.left, cy = (1 - v.y) / 2 * b.height + b.top;
            return Math.atan2(e.clientX - cx, -(e.clientY - cy));
        };
        el.addEventListener('pointerdown', (e) => { if (!this.setup) return; drag = { a: angle(e), g: this.goal }; el.setPointerCapture(e.pointerId); });
        el.addEventListener('pointermove', (e) => {
            if (!drag) return;
            let d = angle(e) - drag.a; d = Math.atan2(Math.sin(d), Math.cos(d));
            if (Math.abs(d) > 2.6) return;
            const g = Math.max(20, Math.min(120, Math.round((drag.g + d / TAU * 120) / 20) * 20));
            if (g !== this.goal) { this.goal = g; this.needle.v += (Math.random() - 0.5) * 3; if (this._onGoal) this._onGoal(g); }
            if (Math.abs(d) > 0.9) drag = { a: angle(e), g: this.goal };
        });
        const up = () => { drag = null; };
        el.addEventListener('pointerup', up); el.addEventListener('pointercancel', up);
    }

    _resize() {
        const w = this.el.clientWidth || innerWidth, h = this.el.clientHeight || innerHeight;
        this.vw = w; this.vh = h;
        this.renderer.setSize(w, h, false);
        this.renderer.domElement.style.width = w + 'px'; this.renderer.domElement.style.height = h + 'px';
        this.camera.aspect = w / Math.max(1, h); this.camera.updateProjectionMatrix();
    }

    // ---------- what the app tells ----------
    setGoal(min) { this.goal = min; }
    setSetup(on) { this.setup = !!on; }
    onGoal(f) { this._onGoal = f; }
    setTime(ms, goal, got) { this.elapsed = ms; this.goal = goal; this.got = got; }
    setQibla(deg) { this.qibla = deg; }
    setInset(px) { this.inset = px; }
    point() { this.sparkU.uT.value = this.time; this._pulse = 1; this.needle.v += 6; }
    done() { this._done = this.time; for (let i = 0; i < 3; i++) setTimeout(() => this.point(), i * 450); }

    start(active) {
        let n = 0, acc = 0;
        const loop = () => {
            this._raf = requestAnimationFrame(loop);
            if (active && !active()) return;
            const dt = Math.min(0.05, this.clock.getDelta());
            if (!this.vw) return;
            this.time += dt;
            this._frame(dt);
            n++; acc += dt * 1000;
            if (n === 90) { if (acc / n > 26 && this.dpr > 1) { this.dpr = Math.max(1, this.dpr * 0.75); this.renderer.setPixelRatio(this.dpr); this._resize(); } n = 0; acc = 0; }
        };
        loop();
    }

    _frame(dt) {
        const t = this.time;
        // the bezel carries the minutes under the index at the top as you study (a notch of 20 = 60°)
        const target = ((this.elapsed / 60000) / 120) * TAU;
        this.goalMark.rotation.y = -(this.goal / 120) * TAU;
        this.bezelV += ((target - this.bezelA) * 60 - this.bezelV * 11) * dt;
        this.bezelA += this.bezelV * dt;
        this.bezel.rotation.y = this.bezelA;
        const p = this.goal ? clamp01(this.elapsed / (this.goal * 60000)) : 0;
        this.dialU.uP.value = lerp(this.dialU.uP.value, p, 1 - Math.exp(-dt * 3));
        this.dialU.uTime.value = t;
        this.bezelU.uStars.value = Math.floor(this.goal / 20); this.bezelU.uGot.value = this.got; this.bezelU.uTime.value = t;
        this._pulse = Math.max(0, (this._pulse || 0) - dt * 0.8); this.bezelU.uPulse.value = this._pulse;
        this.dialU.uGlow.value = this._pulse;
        this.sparkU.uTime.value = t;
        // where the next star is, for the sparks
        const th = (Math.max(1, this.got) / 6) * TAU - this.bezelA;
        this.sparks.position.set(Math.sin(th) * 0.99, 0.3, -Math.cos(th) * 0.99);
        // the needle: north is the phone's real north when it has a compass, else it rests near north and drifts
        const north = this.heading != null ? -this.heading * Math.PI / 180 : Math.sin(t * 0.21) * 0.25 + Math.sin(t * 0.53) * 0.08;
        let d = north - this.needle.a; d = Math.atan2(Math.sin(d), Math.cos(d));
        // a needle in oil: stiff spring, damping, a faint tremble
        this.needle.v += (d * 26 - this.needle.v * 4.2) * dt + (Math.random() - 0.5) * 0.06;
        this.needle.a += this.needle.v * dt;
        this.needleObj.rotation.y = this.needle.a;
        this.qiblaObj.rotation.y = this.needle.a - this.qibla * Math.PI / 180;
        // the hand that holds the compass: a slow, slight breathing tilt
        this.tilt.x = lerp(this.tilt.x, this.tilt.tx, 0.05); this.tilt.y = lerp(this.tilt.y, this.tilt.ty, 0.05);
        const breathe = Math.sin(t * 0.6) * 0.015;
        this.group.rotation.set(this.tilt.x * 0.25 + breathe, 0, this.tilt.y * 0.25);
        // the camera looks down at it, a little from the front; the card at the bottom is left free
        const asp = this.vw / Math.max(1, this.vh), free = 1 - this.inset / Math.max(1, this.vh);
        const dist = Math.max(5.2, 5.2 / Math.min(1, asp * 1.5)) / Math.max(0.6, free) * 0.95;
        this.camera.position.set(Math.sin(this.tilt.y) * 0.6, dist * 0.92, dist * 0.42 + this.tilt.x);
        this.camera.lookAt(0, 0, 0.0);
        this.camera.setViewOffset(this.vw, this.vh, 0, this.inset * 0.5, this.vw, this.vh);
        this.sparkU.uPx.value = this.renderer.getPixelRatio() * this.vh / 150;
        this.renderer.render(this.scene, this.camera);
    }
}
