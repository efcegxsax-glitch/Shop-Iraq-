// تجمع دراسي: the 3D room. A cosy cut-away corner room (a big window with the city outside, sunset by day and stars by
// night, string lights, shelves, lamps, plants, a rug) with a sofa, two armchairs and two chairs round a low table. The
// students are 3D anime characters (VRoid sample models, CC0) sitting with a book: they breathe, blink, look up now and
// then (at the camera or a friend), turn a page, and their hair moves. Furniture: KayKit Furniture Bits (CC0).
// Four looks: sunset (day or night by the clock), a rainy night (rain outside and on the glass, lightning), a café
// (chalkboard menu, warm light, steaming mugs) and winter snow (snow falling, on the ledge, frost on the glass).
// Loaded on demand by js/gather.js. The 3D files live in g3d/ on the website (the phone apps fetch them from there once).
import * as THREE from './vendor/three.module.min.js';
import { OrbitControls } from './vendor/OrbitControls.js';
import { RoomEnvironment } from './vendor/RoomEnvironment.js';
import { GLTFLoader } from './vendor/GLTFLoader.js';
import { VRMLoaderPlugin, VRMUtils } from './vendor/three-vrm.module.min.js';
import { EffectComposer } from './vendor/pp/postprocessing/EffectComposer.js';
import { RenderPass } from './vendor/pp/postprocessing/RenderPass.js';
import { UnrealBloomPass } from './vendor/pp/postprocessing/UnrealBloomPass.js';
import { OutputPass } from './vendor/pp/postprocessing/OutputPass.js';

// the characters a student can be (file name in g3d/c, Arabic name, girl/boy)
export const GCHARS = [
    { id: 'Sendagaya_Shino', n: 'شينو', g: 'f' }, { id: 'Vivi', n: 'فيفي', g: 'f' }, { id: 'HairSample_Female', n: 'ميكا', g: 'f' }, { id: 'Sendagaya_Shibu', n: 'شيبو', g: 'f' },
    { id: 'Victoria_Rubin', n: 'روبين', g: 'f' }, { id: 'Vita', n: 'فيتا', g: 'f' }, { id: 'HairSample_Male', n: 'ريو', g: 'm' }, { id: 'Sakurada_Fumiriya', n: 'فومي', g: 'm' },
];
export const gcharById = (id) => GCHARS.find((c) => c.id === id) || GCHARS[0];
// six seats: two on the sofa, the two armchairs, two chairs in front of the table (backs to the camera)
const SEATS = [[0.0, -1.6, 0], [1.15, -1.6, 0], [-1.55, 0.6, Math.PI / 2], [2.4, 0.5, -Math.PI / 2], [0.0, 1.5, Math.PI], [1.1, 1.5, Math.PI]];
const BOOKC = ['#f27a9e', '#7bc96f', '#f6d55c', '#b58be0', '#6cb4ee', '#f29b6c'];
// a student's subject colours their book
export const SUBJ = { math: ['رياضيات', '#3b82f6'], phys: ['فيزياء', '#8b5cf6'], chem: ['كيمياء', '#14b8a6'], bio: ['أحياء', '#22c55e'], ar: ['عربي', '#ef4444'], en: ['إنكليزي', '#ec4899'], isl: ['إسلامية', '#d4a017'] };
export const THEMES = ['sunset', 'rain', 'cafe', 'snow'];
const lerp = (a, b, k) => a + (b - a) * k;
const cvs = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };

// each look: walls, wainscot, trim, base, curtains, background, lights, exposure, bloom
function pal(th, N) {
    if (th === 'rain') return { wall: '#e3cfb9', wain: '#b89676', trim: '#f3ece2', base: '#3b3f52', cur: '#7f8fae', floor: '#e8dccf', bg: ['#3a4459', '#171b27'], hemi: [0x9aa8c8, 0x3a3440, 0.32], sun: [0xa9b8d8, 0.55], spot: [0x9fb4d8, 10], lamp: [8, 4.5], exp: 0.9, env: 0.22, bloom: 0.42, dark: true };
    if (th === 'cafe') return { wall: '#8a5d3f', wain: '#4a2f1f', trim: '#c99d66', base: '#2e1f17', cur: '#a3413b', floor: '#b08868', bg: ['#3a2a22', '#140d0a'], hemi: [0xffd9b0, 0x3a2418, 0.3], sun: [0xffc890, 0.45], spot: [0xffb070, 8], lamp: [7, 4], exp: 0.95, env: 0.25, bloom: 0.45, dark: true };
    if (th === 'snow') return N ? { wall: '#d3dbe8', wain: '#9fb0c8', trim: '#ffffff', base: '#2c3a54', cur: '#8fa6c8', floor: '#ffffff', bg: ['#1f2c48', '#0b1222'], hemi: [0x9fb4ff, 0x2a3040, 0.3], sun: [0xa9c0ff, 0.8], spot: [0x9fb8ff, 16], lamp: [7, 4], exp: 0.85, env: 0.2, bloom: 0.45, dark: true }
        : { wall: '#eef2f7', wain: '#c8d5e6', trim: '#ffffff', base: '#9fb6d0', cur: '#b7cbe6', floor: '#ffffff', bg: ['#e3ecf6', '#b9c9dc'], hemi: [0xe8f0ff, 0x9aa8bc, 0.45], sun: [0xe6eeff, 1.8], spot: [0xcfe0ff, 22], lamp: [5, 2.5], exp: 0.8, env: 0.32, bloom: 0.16, dark: false };
    return N ? { wall: '#c7b6d8', wain: '#9d88b5', trim: '#ffffff', base: '#3a2d4a', cur: '#8e7ac9', floor: '#ffffff', bg: ['#2a2046', '#0f0b1c'], hemi: [0x8f8cff, 0x3a2a40, 0.3], sun: [0x9fb4ff, 0.9], spot: [0x8f9cff, 18], lamp: [6, 3], exp: 0.85, env: 0.2, bloom: 0.5, dark: true }
        : { wall: '#f6e6d6', wain: '#e9cdb4', trim: '#ffffff', base: '#e8a98e', cur: '#f4a7a3', floor: '#ffffff', bg: ['#ffd9c2', '#f3b9a8'], hemi: [0xfff1e6, 0xb08a7a, 0.4], sun: [0xffd2a0, 2.6], spot: [0xffb98a, 30], lamp: [3, 1.5], exp: 0.82, env: 0.3, bloom: 0.12, dark: false };
}

// what you see through the window (a canvas painted once)
function sky(th, N) {
    const W = 1024, H = 576, c = cvs(W, H), g = c.getContext('2d'); let s = 3; const r = () => (s = (s * 16807) % 2147483647) / 2147483647;
    const grad = (st) => { const gr = g.createLinearGradient(0, 0, 0, H); st.forEach(([o, col]) => gr.addColorStop(o, col)); g.fillStyle = gr; g.fillRect(0, 0, W, H); };
    const glow = (x, y, rad, col) => { const gr = g.createRadialGradient(x, y, 0, x, y, rad); gr.addColorStop(0, col); gr.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = gr; g.fillRect(x - rad, y - rad, rad * 2, rad * 2); };
    const stars = (n, h) => { for (let i = 0; i < n; i++) { g.fillStyle = `rgba(255,255,255,${r() * 0.9})`; g.fillRect(r() * W, r() * h, 2, 2); } };
    const moon = (x, y, bg) => { glow(x, y, 120, 'rgba(255,245,210,.25)'); g.fillStyle = '#fff7dc'; g.beginPath(); g.arc(x, y, 44, 0, 7); g.fill(); g.fillStyle = bg; g.beginPath(); g.arc(x + 24, y - 14, 40, 0, 7); g.fill(); };
    const city = (n, h0, hv, fill, lit, dens) => { for (let i = 0; i < n; i++) { const w = 30 + r() * 46, hh = h0 + r() * hv, x = i * (W / n) - 12 + r() * 14; g.fillStyle = fill; g.fillRect(x, H - hh, w, hh); if (lit) { g.fillStyle = lit; for (let y = H - hh + 10; y < H - 8; y += 16) for (let xx = x + 5; xx < x + w - 8; xx += 11) if (r() < dens) g.fillRect(xx, y, 5, 7); } } };
    if (th === 'rain') {
        grad([[0, '#1d2433'], [0.55, '#384257'], [1, '#56617a']]);
        city(22, 150, 200, 'rgba(78,88,110,.85)', 'rgba(255,214,150,.35)', 0.18);
        const f = g.createLinearGradient(0, H * 0.45, 0, H); f.addColorStop(0, 'rgba(150,165,190,0)'); f.addColorStop(1, 'rgba(150,165,190,.35)'); g.fillStyle = f; g.fillRect(0, 0, W, H);
        city(16, 70, 170, '#1a1f2b', 'rgba(255,200,120,.95)', 0.42);
        [[220, 470], [610, 500], [890, 460]].forEach(([x, y]) => glow(x, y, 70, 'rgba(255,190,110,.35)'));
    } else if (th === 'cafe') {
        grad([[0, '#17132a'], [0.6, '#3a2846'], [1, '#61404a']]); stars(60, 200);
        for (let i = 0; i < 6; i++) { // the shops across the street
            const x = i * 176 - 30, w = 166, hh = 330 + r() * 120; g.fillStyle = ['#3b2a35', '#2f2638', '#43302c'][i % 3]; g.fillRect(x, H - hh, w, hh);
            g.fillStyle = 'rgba(255,200,120,.9)'; for (let y = H - hh + 24; y < H - 190; y += 52) for (let k = 0; k < 3; k++) if (r() < 0.65) g.fillRect(x + 18 + k * 50, y, 30, 34);
            const sw = g.createLinearGradient(0, H - 150, 0, H); sw.addColorStop(0, 'rgba(255,190,110,.95)'); sw.addColorStop(1, 'rgba(255,150,80,.6)'); g.fillStyle = sw; g.fillRect(x + 14, H - 150, w - 28, 150);
            for (let k = 0; k < 7; k++) { g.fillStyle = k % 2 ? '#f3e7d3' : ['#c0392b', '#2e7d5b', '#2f5fa8'][i % 3]; g.beginPath(); g.moveTo(x + 6 + k * 22, H - 186); g.lineTo(x + 28 + k * 22, H - 186); g.lineTo(x + 32 + k * 22, H - 150); g.lineTo(x + 2 + k * 22, H - 150); g.fill(); }
        }
        [[170, 250], [520, 235], [860, 255]].forEach(([x, y]) => { g.fillStyle = '#15111c'; g.fillRect(x - 3, y, 6, H - y); glow(x, y, 90, 'rgba(255,200,120,.55)'); g.fillStyle = '#ffe2a8'; g.beginPath(); g.arc(x, y, 9, 0, 7); g.fill(); });
        g.strokeStyle = 'rgba(30,20,30,.8)'; g.lineWidth = 2; g.beginPath(); g.moveTo(0, 150); g.quadraticCurveTo(W / 2, 230, W, 150); g.stroke();
        for (let k = 0; k < 26; k++) { const x = k * 40 + 12, y = 150 + Math.sin(k / 25 * Math.PI) * 78; g.fillStyle = ['#ffd27a', '#ff9db0', '#9be0ff'][k % 3]; g.beginPath(); g.arc(x, y + 6, 5, 0, 7); g.fill(); glow(x, y + 6, 16, 'rgba(255,220,150,.35)'); }
    } else if (th === 'snow') {
        if (N) { grad([[0, '#0b1430'], [0.6, '#20335a'], [1, '#3a4e78']]); stars(120, 330); moon(780, 150, '#101a3a'); }
        else { grad([[0, '#6f88ad'], [0.6, '#9fb3cf'], [1, '#c9d6e6']]); glow(260, 130, 160, 'rgba(255,255,255,.35)'); }
        g.fillStyle = N ? '#5d6f96' : '#e8eff8'; g.beginPath(); g.moveTo(0, H - 170); for (let x = 0; x <= W; x += 64) g.lineTo(x, H - 170 - Math.sin(x / 170) * 50 - 30); g.lineTo(W, H); g.lineTo(0, H); g.fill();
        const pine = (x, b, h) => { for (let k = 0; k < 3; k++) { const y = b - k * h * 0.28, w = h * (0.45 - k * 0.1); g.fillStyle = N ? '#1c3a3a' : '#2f5d4f'; g.beginPath(); g.moveTo(x, y - h * 0.42); g.lineTo(x - w, y); g.lineTo(x + w, y); g.fill(); g.fillStyle = N ? '#dfe8f8' : '#ffffff'; g.beginPath(); g.moveTo(x, y - h * 0.42); g.lineTo(x - w * 0.45, y - h * 0.24); g.lineTo(x + w * 0.45, y - h * 0.24); g.fill(); } };
        for (let i = 0; i < 6; i++) { // little houses with snow on the roofs
            const x = 70 + i * 165 + r() * 30, w = 90 + r() * 30, h = 70 + r() * 30, b = H - 40 - r() * 30;
            g.fillStyle = N ? '#3a3550' : ['#c98f6a', '#8fa8c4', '#d9b48a'][i % 3]; g.fillRect(x, b - h, w, h);
            g.fillStyle = N ? '#e4ecfa' : '#ffffff'; g.beginPath(); g.moveTo(x - 12, b - h + 4); g.lineTo(x + w / 2, b - h - 46); g.lineTo(x + w + 12, b - h + 4); g.fill();
            g.fillStyle = N ? 'rgba(255,200,120,.95)' : '#5e7fa8'; g.fillRect(x + 14, b - h + 22, 22, 22); g.fillRect(x + w - 36, b - h + 22, 22, 22); if (N) glow(x + w / 2, b - h / 2, 60, 'rgba(255,190,110,.25)');
            pine(x + w + 26, b + 4, 90 + r() * 40);
        }
        g.fillStyle = N ? '#c6d3ea' : '#ffffff'; g.fillRect(0, H - 46, W, 46);
    } else if (N) { grad([[0, '#0b1240'], [0.7, '#3a2a6e'], [1, '#a55a8a']]); stars(160, 380); moon(740, 160, '#0b1240'); city(26, 60, 170, 'rgba(10,10,30,.95)', 'rgba(255,215,140,.85)', 0.25); }
    else {
        grad([[0, '#6a8fe0'], [0.45, '#f5a6b0'], [0.8, '#ffc98a'], [1, '#ffe3b0']]); g.fillStyle = 'rgba(255,240,210,.95)'; g.beginPath(); g.arc(640, 430, 70, 0, 7); g.fill();
        g.fillStyle = 'rgba(255,255,255,.75)'; [[180, 170], [420, 130], [760, 230]].forEach(([x, y]) => { for (let k = 0; k < 6; k++) { g.beginPath(); g.arc(x + k * 34, y + Math.sin(k) * 10, 30 + (k % 3) * 8, 0, 7); g.fill(); } });
        city(26, 60, 170, 'rgba(140,90,120,.55)');
    }
    return c;
}
// rain running down the glass
const RAIN_V = 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }';
const RAIN_F = `uniform float t; varying vec2 vUv;
float h(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float slide(vec2 uv, float sc, float sp){
    vec2 g = vec2(sc * 1.7, sc); vec2 p = uv * g; float col = floor(p.x); float r = h(vec2(col, sc));
    p.y += t * sp * (0.6 + r) + r * 13.0; vec2 id = vec2(col, floor(p.y)); vec2 f = fract(p) - 0.5; float q = h(id);
    f.x += (h(id + 3.1) - 0.5) * 0.5 + sin(p.y * 6.0 + col) * 0.04;
    float head = smoothstep(0.11, 0.06, length(f * vec2(1.0, 0.75)));
    float trail = smoothstep(0.03, 0.0, abs(f.x)) * smoothstep(0.0, 0.5, f.y) * 0.35;
    return max(head, trail) * step(0.5, q);
}
float dots(vec2 uv, float sc){ vec2 p = uv * vec2(sc * 1.7, sc); vec2 id = floor(p); vec2 f = fract(p) - 0.5 + (vec2(h(id), h(id + 7.0)) - 0.5) * 0.6; float life = fract(t * 0.12 + h(id + 2.0)); return smoothstep(0.07, 0.02, length(f)) * smoothstep(1.0, 0.6, life) * step(0.55, h(id + 5.0)); }
void main(){ float a = max(slide(vUv, 5.0, 0.35), slide(vUv + 0.37, 8.0, 0.22)); a = max(a, dots(vUv, 16.0) * 0.8); gl_FragColor = vec4(0.8, 0.86, 0.96, 0.06 + a * 0.4); }`;

export class Gather3D {
    constructor(root, opt = {}) {
        this.root = root; this.base = opt.base || '';
        const mobile = /Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent);
        this.q = (navigator.hardwareConcurrency || 4) <= 4 || (navigator.deviceMemory || 4) <= 3 ? 'low' : mobile ? 'med' : 'high';
        const h = new Date().getHours() + new Date().getMinutes() / 60; this.night = opt.night != null ? opt.night : (h < 5.5 || h > 18.5);
        this.th = THEMES.includes(opt.th) ? opt.th : 'sunset'; const P = this.P = pal(this.th, this.night);
        const R = this.R = new THREE.WebGLRenderer({ antialias: this.q !== 'high', powerPreference: 'high-performance' });
        R.setPixelRatio(Math.min(window.devicePixelRatio || 1, this.q === 'low' ? 1.25 : this.q === 'med' ? 1.75 : 2));
        R.toneMapping = THREE.ACESFilmicToneMapping; R.toneMappingExposure = P.exp; R.outputColorSpace = THREE.SRGBColorSpace;
        R.shadowMap.enabled = this.q !== 'low'; R.shadowMap.type = THREE.PCFSoftShadowMap; R.shadowMap.autoUpdate = false;
        R.domElement.className = 'gt-canvas'; root.appendChild(R.domElement);
        const S = this.S = new THREE.Scene();
        S.environment = new THREE.PMREMGenerator(R).fromScene(new RoomEnvironment(), 0.04).texture; S.environmentIntensity = P.env;
        const bg = cvs(4, 256), g = bg.getContext('2d'), gr = g.createLinearGradient(0, 0, 0, 256);
        gr.addColorStop(0, P.bg[0]); gr.addColorStop(1, P.bg[1]);
        g.fillStyle = gr; g.fillRect(0, 0, 4, 256); S.background = new THREE.CanvasTexture(bg); S.background.colorSpace = THREE.SRGBColorSpace;
        this.C = new THREE.PerspectiveCamera(40, 1, 0.1, 100);
        this.ctl = new OrbitControls(this.C, R.domElement);
        Object.assign(this.ctl, { enableDamping: true, dampingFactor: 0.07, enablePan: false, minDistance: 2.6, maxDistance: 15, minPolarAngle: 0.35, maxPolarAngle: 1.32, minAzimuthAngle: -0.35, maxAzimuthAngle: 1.4, autoRotate: true, autoRotateSpeed: 0.18 });
        R.domElement.addEventListener('pointerdown', () => { this.ctl.autoRotate = false; clearTimeout(this._ar); this._ar = setTimeout(() => { this.ctl.autoRotate = true; }, 12000); });
        this.L = new GLTFLoader(); this.L.register((p) => new VRMLoaderPlugin(p));
        this.kids = new Map(); this.T = 0; this.bulbs = []; this.steam = [];
        this._room(); this._lights(); this._dust(); this._weather();
        this.ready = this._furniture();
        if (this.q !== 'low') {
            const comp = this.comp = new EffectComposer(R); comp.addPass(new RenderPass(S, this.C));
            this.bloom = new UnrealBloomPass(new THREE.Vector2(256, 256), P.bloom, 0.4, 0.9); comp.addPass(this.bloom); comp.addPass(new OutputPass());
        }
        this.resize(); this._ro = new ResizeObserver(() => this.resize()); this._ro.observe(root);
    }
    _load(u) { return new Promise((ok, no) => this.L.load(this.base + u, ok, undefined, no)); }

    // ----- the room: a cut-away corner on a thick base -----
    _room() {
        const S = this.S, P = this.P, std = (c, r = 0.7, o = {}) => new THREE.MeshStandardMaterial(Object.assign({ color: c, roughness: r }, o));
        const ct = (c, rep) => { const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; if (rep) { t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(...rep); } return t; };
        const add = (m, cast = true) => { m.castShadow = cast; m.receiveShadow = true; S.add(m); return m; };
        const box = (w, h, d, mat, x, y, z, cast = true) => { const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat); m.position.set(x, y, z); return add(m, cast); };
        const RW = 7.2, RD = 6.0, WH = 3.4, X0 = -RW / 2, Z0 = -RD / 2; this.dim = { X0, Z0, RW, RD };
        { // oak floor planks
            const c = cvs(1024, 1024), g = c.getContext('2d'); let s = 7; const r = () => (s = (s * 16807) % 2147483647) / 2147483647;
            for (let i = 0; i < 16; i++) { const y = i * 64; g.fillStyle = `hsl(${28 + r() * 5}, ${42 + r() * 10}%, ${58 + r() * 9}%)`; g.fillRect(0, y, 1024, 64); for (let k = 0; k < 40; k++) { g.strokeStyle = `rgba(120,70,30,${0.05 + r() * 0.08})`; g.lineWidth = 1 + r() * 2; g.beginPath(); const yy = y + r() * 64; g.moveTo(0, yy); g.bezierCurveTo(300, yy + (r() - 0.5) * 6, 700, yy + (r() - 0.5) * 6, 1024, yy); g.stroke(); } g.fillStyle = 'rgba(90,50,20,.45)'; g.fillRect(0, y, 1024, 2); g.fillRect(r() * 1024, y, 2, 64); }
            const fl = new THREE.Mesh(new THREE.BoxGeometry(RW, 0.3, RD), [std('#c79a6c'), std('#c79a6c'), std(P.floor, 0.55, { map: ct(c, [2, 2]) }), std('#8a5a38'), std('#a8764c'), std('#a8764c')]); fl.position.set(0, -0.15, 0); add(fl, false);
            box(RW + 0.02, 0.5, RD + 0.02, std(P.base, 0.8), 0, -0.55, 0, false);
        }
        const wallM = std(P.wall, 0.9), trimM = std(P.trim, 0.5), wain = std(P.wain, 0.8);
        const WX = 0.6, WW = 3.0, WB = 0.95, WT = 2.75; this.win = { WX, Z0, WW, WB, WT };
        box(WX - WW / 2 - X0, WH, 0.22, wallM, (X0 + WX - WW / 2) / 2, WH / 2, Z0 - 0.11, false);
        box(RW / 2 - (WX + WW / 2), WH, 0.22, wallM, (WX + WW / 2 + RW / 2) / 2, WH / 2, Z0 - 0.11, false);
        box(WW, WB, 0.22, wallM, WX, WB / 2, Z0 - 0.11, false); box(WW, WH - WT, 0.22, wallM, WX, (WT + WH) / 2, Z0 - 0.11, false);
        box(0.22, WH, RD + 0.22, wallM, X0 - 0.11, WH / 2, -0.11, false);
        box(RW, 0.9, 0.04, wain, 0, 0.45, Z0 + 0.02, false); box(0.04, 0.9, RD, wain, X0 + 0.02, 0.45, 0, false);
        box(RW, 0.06, 0.07, trimM, 0, 0.92, Z0 + 0.04, false); box(0.07, 0.06, RD, trimM, X0 + 0.04, 0.92, 0, false);
        // window: frame, cross, sill, the city outside, curtains
        [[WW + 0.16, 0.1, WX, WT + 0.05], [WW + 0.16, 0.1, WX, WB - 0.05], [0.1, WT - WB, WX - WW / 2 - 0.03, (WT + WB) / 2], [0.1, WT - WB, WX + WW / 2 + 0.03, (WT + WB) / 2], [0.05, WT - WB, WX, (WT + WB) / 2], [WW, 0.05, WX, (WT + WB) / 2 + 0.25]].forEach(([w, hh, x, y]) => box(w, hh, 0.12, trimM, x, y, Z0 + 0.02, false));
        box(WW + 0.4, 0.07, 0.35, trimM, WX, WB - 0.02, Z0 + 0.12);
        // the view: a painted plane set back behind the wall, so it moves with depth as the camera turns
        this.skyM = new THREE.MeshBasicMaterial({ map: ct(sky(this.th, this.night)), toneMapped: false });
        const v = new THREE.Mesh(new THREE.PlaneGeometry(4.4, 2.5), this.skyM); v.position.set(WX, 1.75, Z0 - 0.6); S.add(v);
        [-1, 1].forEach((sd) => { const gg = new THREE.PlaneGeometry(0.7, 2.5, 24, 1), p = gg.attributes.position; for (let i = 0; i < p.count; i++) p.setZ(i, Math.sin(p.getX(i) * 26) * 0.05); gg.computeVertexNormals(); const cu = new THREE.Mesh(gg, std(P.cur, 0.9, { side: THREE.DoubleSide })); cu.position.set(WX + sd * (WW / 2 + 0.25), 1.75, Z0 + 0.12); add(cu); });
        box(WW + 1.6, 0.04, 0.04, std('#c9a56e', 0.3, { metalness: 0.8 }), WX, 3.0, Z0 + 0.15, false);
        // the room's clock above the window: the shared timer
        this.clockC = cvs(512, 160); this.clockT = ct(this.clockC); this.setClock('', '');
        const ck = new THREE.Mesh(new THREE.PlaneGeometry(1.5, 0.47), new THREE.MeshBasicMaterial({ map: this.clockT, transparent: true, toneMapped: false })); ck.position.set(WX, 3.13, Z0 + 0.05); S.add(ck);
        // string lights along the top of both walls
        const pts = []; for (let i = 0; i <= 22; i++) { const u = i / 22; pts.push(u < 0.45 ? new THREE.Vector3(X0 + 0.15, 2.93 - Math.sin(u / 0.45 * Math.PI * 2) * 0.08, RD / 2 - 0.4 - (u / 0.45) * (RD - 0.55)) : new THREE.Vector3(X0 + 0.15 + (u - 0.45) / 0.55 * (RW - 0.5), 2.95 - Math.abs(Math.sin((u - 0.45) / 0.55 * Math.PI * 3)) * 0.16, Z0 + 0.15)); }
        const gc = cvs(64, 64), gx = gc.getContext('2d'), rr = gx.createRadialGradient(32, 32, 0, 32, 32, 32); rr.addColorStop(0, 'rgba(255,220,150,1)'); rr.addColorStop(1, 'rgba(255,200,120,0)'); gx.fillStyle = rr; gx.fillRect(0, 0, 64, 64); const gt = ct(gc);
        pts.forEach((p, i) => { const b = new THREE.Mesh(new THREE.SphereGeometry(0.04, 10, 8), new THREE.MeshBasicMaterial({ color: ['#ffe7a8', '#ffc0d0', '#c8e6ff'][i % 3], toneMapped: false })); b.position.copy(p); S.add(b); const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: gt, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, opacity: P.dark ? 0.9 : 0.5 })); sp.scale.setScalar(0.5); sp.position.copy(p); S.add(sp); this.bulbs.push(sp); });
        S.add(new THREE.Line(new THREE.BufferGeometry().setFromPoints(pts), new THREE.LineBasicMaterial({ color: '#4a3a30' })));
        if (this.th === 'cafe') this._cafe(std, box, ct);
        if (this.th === 'cafe' || this.th === 'snow') this._mugs(std);
    }
    async _furniture() {
        const put = async (name, x, z, ry = 0, y = 0, s = 0.66) => { try { const o = (await this._load('g3d/f/' + name + '.gltf')).scene; o.scale.setScalar(s); o.position.set(x, y, z); o.rotation.y = ry; o.traverse((m) => { if (m.isMesh) { m.castShadow = true; m.receiveShadow = true; m.material.envMapIntensity = 0.6; } }); this.S.add(o); } catch (e) { /* one piece missing: the room still opens */ } };
        await Promise.all([
            put('rug_oval_A', 0.5, 0.35, 0, 0.005, 0.9), put('couch_pillows', 0.55, -2.0, 0), put('armchair_pillows', -1.9, 0.6, Math.PI / 2), put('armchair_pillows', 2.75, 0.5, -Math.PI / 2),
            put('table_low', 0.5, 0.35, 0), put('book_set', 0.15, 0.25, 0.4, 0.34), put('cactus_small_A', 0.95, 0.5, 0, 0.34), put('book_single', 0.7, 0.05, -0.3, 0.34),
            put('chair_A_wood', 0.0, 1.62, Math.PI), put('chair_A_wood', 1.1, 1.62, Math.PI),
            put('cabinet_medium_decorated', -3.15, -1.0, Math.PI / 2), put('lamp_table', -3.15, -0.35, 0, 1.21), put('lamp_standing', -2.9, -2.6, 0), put('cactus_medium_A', 2.9, -2.55, 0),
            put('shelf_B_large_decorated', -3.43, 1.6, Math.PI / 2, 1.75), this.th === 'cafe' ? null : put('pictureframe_large_A', -2.4, -2.9, 0, 1.55), put('pictureframe_medium', 2.6, -2.9, 0, 1.75), put('pictureframe_small_B', 3.15, -2.9, 0, 1.45),
            put('shelf_A_small', -3.43, -1.0, Math.PI / 2, 2.2), put('pillow_A', -1.85, 0.25, 0.3, 0.45), put('cactus_small_B', 2.55, -2.35, 0, 0.0),
        ]);
        this.R.shadowMap.needsUpdate = true;
    }
    _lights() {
        const S = this.S, P = this.P, D = P.dark, { WX, Z0 } = this.win;
        S.add(new THREE.HemisphereLight(P.hemi[0], P.hemi[1], P.hemi[2]));
        const sun = new THREE.DirectionalLight(P.sun[0], P.sun[1]); sun.position.set(D ? -6 : 5, 9, D ? 8 : 6);
        sun.castShadow = this.q !== 'low'; sun.shadow.mapSize.set(this.q === 'high' ? 2048 : 1024, this.q === 'high' ? 2048 : 1024); Object.assign(sun.shadow.camera, { left: -6, right: 6, top: 6, bottom: -6 }); sun.shadow.radius = 6; sun.shadow.bias = -0.0005; S.add(sun);
        const wl = this.wl = new THREE.SpotLight(P.spot[0], P.spot[1], 12, 0.7, 0.8, 1.4); wl.position.set(WX, 2.3, Z0 - 0.6); wl.target.position.set(WX, 0, 0.8); S.add(wl, wl.target);
        const l1 = new THREE.PointLight(0xffc27a, P.lamp[0], 7, 1.6); l1.position.set(-2.9, 1.95, -2.6); S.add(l1);
        const l2 = new THREE.PointLight(0xffc27a, P.lamp[1], 5, 1.6); l2.position.set(-3.1, 1.6, -0.35); S.add(l2);
    }
    // the café: a chalkboard menu on the wall and a warm light over it
    _cafe(std, box, ct) {
        const S = this.S, { Z0 } = this.win, c = cvs(512, 384), g = c.getContext('2d'); let s = 11; const r = () => (s = (s * 16807) % 2147483647) / 2147483647;
        g.fillStyle = '#26332c'; g.fillRect(0, 0, 512, 384); for (let i = 0; i < 40; i++) { g.fillStyle = `rgba(255,255,255,${r() * 0.04})`; g.beginPath(); g.ellipse(r() * 512, r() * 384, 30 + r() * 60, 10 + r() * 20, r() * 3, 0, 7); g.fill(); }
        const F = '"Readex Pro", Tahoma, sans-serif'; g.direction = 'rtl'; g.textAlign = 'center'; g.fillStyle = '#f6f0e2'; g.font = '700 46px ' + F; g.fillText('قائمة اليوم', 256, 66);
        g.strokeStyle = '#f6c56b'; g.lineWidth = 3; g.beginPath(); g.moveTo(150, 86); g.quadraticCurveTo(256, 96, 362, 86); g.stroke();
        [['قهوة تركية', '2000'], ['شاي بالهيل', '1000'], ['كيك شوكولا', '3000'], ['عصير برتقال', '2500']].forEach(([n, p], i) => {
            const y = 140 + i * 48; g.fillStyle = '#f6f0e2'; g.font = '500 30px ' + F; g.textAlign = 'right'; g.fillText(n, 470, y); g.textAlign = 'left'; g.fillStyle = '#ffd98a'; g.fillText(p, 42, y);
            g.fillStyle = 'rgba(246,240,226,.35)'; for (let x = 150; x < 300; x += 12) g.fillRect(x, y - 8, 4, 3);
        });
        g.textAlign = 'center'; g.fillStyle = '#9fe3c4'; g.font = '600 26px ' + F; g.fillText('الدراسة هنا ببلاش ✦', 256, 352);
        box(1.52, 1.14, 0.05, std('#6b4528', 0.6), -1.9, 1.78, Z0 + 0.03, false);
        const bd = new THREE.Mesh(new THREE.PlaneGeometry(1.4, 1.02), new THREE.MeshStandardMaterial({ map: ct(c), roughness: 0.95 })); bd.position.set(-1.9, 1.78, Z0 + 0.065); S.add(bd);
        // the café's own warm light from the left
        const l = new THREE.PointLight(0xffb060, 4, 6, 1.6); l.position.set(-1.9, 2.6, Z0 + 0.8); S.add(l);
    }
    // warm drinks on the table, with steam
    _mugs(std) {
        const S = this.S, gc = cvs(64, 64), gx = gc.getContext('2d'), rr = gx.createRadialGradient(32, 32, 0, 32, 32, 32); rr.addColorStop(0, 'rgba(255,255,255,.9)'); rr.addColorStop(1, 'rgba(255,255,255,0)'); gx.fillStyle = rr; gx.fillRect(0, 0, 64, 64);
        const st = new THREE.CanvasTexture(gc);
        [[0.32, 0.6, '#f4efe6'], [0.78, 0.18, this.th === 'snow' ? '#c0392b' : '#2f5d4f']].forEach(([x, z, col]) => {
            const m = std(col, 0.35), y = 0.345, cup = new THREE.Mesh(new THREE.CylinderGeometry(0.045, 0.04, 0.09, 20), m); cup.position.set(x, y + 0.045, z); cup.castShadow = true; S.add(cup);
            const hd = new THREE.Mesh(new THREE.TorusGeometry(0.025, 0.007, 8, 16), m); hd.position.set(x + 0.05, y + 0.05, z); S.add(hd);
            const top = new THREE.Mesh(new THREE.CircleGeometry(0.04, 20), std('#5a3218', 0.2)); top.rotation.x = -Math.PI / 2; top.position.set(x, y + 0.085, z); S.add(top);
            for (let k = 0; k < 3; k++) { const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: st, transparent: true, depthWrite: false, opacity: 0 })); S.add(sp); this.steam.push({ sp, x, y: y + 0.1, z, ph: k / 3 + Math.random() * 0.1 }); }
        });
    }
    // rain or snow falling outside, rain on the glass, snow on the sill, frost
    _weather() {
        const S = this.S, th = this.th, { WX, Z0, WW, WB, WT } = this.win, lo = this.q === 'low', rnd = (a, b) => a + Math.random() * (b - a);
        this.wz = { x0: WX - 1.9, x1: WX + 1.9, y0: 0.55, y1: 2.95, z0: Z0 - 0.56, z1: Z0 - 0.26 };
        const W = this.wz;
        if (th === 'rain') {
            const n = lo ? 220 : 480, a = new Float32Array(n * 6), sp = new Float32Array(n);
            for (let i = 0; i < n; i++) { const x = rnd(W.x0, W.x1), y = rnd(W.y0, W.y1), z = rnd(W.z0, W.z1), L = rnd(0.12, 0.22); a.set([x, y, z, x + 0.02, y - L, z], i * 6); sp[i] = rnd(7, 10); }
            const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(a, 3));
            S.add(new THREE.LineSegments(g, new THREE.LineBasicMaterial({ color: '#d5def0', transparent: true, opacity: 0.6, depthWrite: false })));
            this.rain = { g, sp };
            const gm = new THREE.ShaderMaterial({ uniforms: { t: { value: 0 } }, vertexShader: RAIN_V, fragmentShader: RAIN_F, transparent: true, depthWrite: false });
            const gl = new THREE.Mesh(new THREE.PlaneGeometry(WW - 0.02, WT - WB - 0.02), gm); gl.position.set(WX, (WT + WB) / 2, Z0 - 0.07); S.add(gl); this.glassU = gm.uniforms;
            this.nextBolt = rnd(4, 9); this.bolt = -1;
        }
        if (th === 'snow') {
            const n = lo ? 220 : 520, a = new Float32Array(n * 3), sp = new Float32Array(n), ph = new Float32Array(n);
            for (let i = 0; i < n; i++) { a.set([rnd(W.x0, W.x1), rnd(W.y0, W.y1), rnd(W.z0, W.z1)], i * 3); sp[i] = rnd(0.25, 0.5); ph[i] = rnd(0, 7); }
            const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(a, 3));
            const fc = cvs(32, 32), fx = fc.getContext('2d'), fr = fx.createRadialGradient(16, 16, 0, 16, 16, 16); fr.addColorStop(0, 'rgba(255,255,255,1)'); fr.addColorStop(0.5, 'rgba(255,255,255,.8)'); fr.addColorStop(1, 'rgba(255,255,255,0)'); fx.fillStyle = fr; fx.fillRect(0, 0, 32, 32);
            S.add(new THREE.Points(g, new THREE.PointsMaterial({ map: new THREE.CanvasTexture(fc), size: 0.085, transparent: true, depthWrite: false, toneMapped: false })));
            this.snow = { g, sp, ph };
            // snow on the window ledge, frost in the corners of the glass
            const sn = new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: 0.9 });
            const ledge = new THREE.Mesh(new THREE.CapsuleGeometry(0.05, WW - 0.1, 4, 12), sn); ledge.rotation.z = Math.PI / 2; ledge.scale.set(1, 1, 1.9); ledge.position.set(WX, WB + 0.01, Z0 - 0.11); S.add(ledge);
            const c = cvs(512, 320), f = c.getContext('2d');
            [[0, 0], [512, 0], [0, 320], [512, 320]].forEach(([x, y]) => { const gr = f.createRadialGradient(x, y, 0, x, y, 190); gr.addColorStop(0, 'rgba(240,248,255,.85)'); gr.addColorStop(0.55, 'rgba(230,242,255,.25)'); gr.addColorStop(1, 'rgba(230,242,255,0)'); f.fillStyle = gr; f.fillRect(0, 0, 512, 320); });
            const bt = f.createLinearGradient(0, 250, 0, 320); bt.addColorStop(0, 'rgba(240,248,255,0)'); bt.addColorStop(1, 'rgba(240,248,255,.8)'); f.fillStyle = bt; f.fillRect(0, 0, 512, 320);
            const ft = new THREE.CanvasTexture(c); ft.colorSpace = THREE.SRGBColorSpace;
            const gl = new THREE.Mesh(new THREE.PlaneGeometry(WW - 0.02, WT - WB - 0.02), new THREE.MeshBasicMaterial({ map: ft, transparent: true, depthWrite: false })); gl.position.set(WX, (WT + WB) / 2, Z0 - 0.07); S.add(gl);
        }
    }
    _dust() {
        const { WX, Z0 } = this.win, n = 80, g = new THREE.BufferGeometry(), a = new Float32Array(n * 3);
        for (let i = 0; i < n; i++) a.set([WX + (Math.random() - 0.5) * 2.6, 0.4 + Math.random() * 2.4, Z0 + 0.3 + Math.random() * 3], i * 3);
        g.setAttribute('position', new THREE.BufferAttribute(a, 3)); this.dustG = g;
        this.S.add(new THREE.Points(g, new THREE.PointsMaterial({ color: this.P.dark ? '#b9c4ff' : '#ffe6c0', size: 0.025, transparent: true, opacity: 0.7, depthWrite: false, blending: THREE.AdditiveBlending })));
    }
    resize() {
        const w = this.root.clientWidth || 360, h = this.root.clientHeight || 640, tall = w / h < 0.8;
        this.R.setSize(w, h, false); if (this.comp) this.comp.setSize(w, h);
        this.C.aspect = w / h; this.C.fov = tall ? 48 : 32; this.C.updateProjectionMatrix();
        if (this._tall !== tall) { this._tall = tall; this.C.position.set(...(tall ? [3.6, 8.2, 9.6] : [5.0, 4.6, 7.8])); this.ctl.target.set(tall ? 0.35 : 0.0, tall ? 0.5 : 0.9, -0.5); this.ctl.update(); }
    }
    // the room's clock (the shared timer)
    setClock(time, sub) {
        const c = this.clockC, g = c.getContext('2d'); g.clearRect(0, 0, 512, 160);
        g.fillStyle = 'rgba(40,30,60,.82)'; g.beginPath(); g.roundRect(8, 8, 496, 144, 36); g.fill(); g.strokeStyle = '#e9c27a'; g.lineWidth = 6; g.stroke();
        g.textAlign = 'center'; g.fillStyle = '#fff2d0'; g.font = '800 78px "Readex Pro", Tahoma, sans-serif'; g.fillText(time || '--:--', 256, 98);
        g.fillStyle = '#e9c27a'; g.font = '600 26px "Readex Pro", Tahoma, sans-serif'; g.fillText(sub || 'المؤقت المشترك', 256, 136);
        if (this.clockT) this.clockT.needsUpdate = true;
    }

    // ----- students -----
    // list: [{ uid, name, char, seat, me, st }]
    setMembers(list) {
        const want = new Map(list.filter((m) => Number.isInteger(m.seat) && m.seat >= 0 && m.seat < SEATS.length).map((m) => [m.uid, m]));
        this.kids.forEach((k, uid) => { const m = want.get(uid); if (!m || m.char !== k.char || m.seat !== k.seat) { this._remove(uid); } else { k.m = m; if (k.cov && k.sub !== m.sub) { k.sub = m.sub; k.cov.color.set(this._bookC(m)); } } });
        want.forEach((m, uid) => { if (!this.kids.has(uid)) this._add(m); });
    }
    _bookC(m) { return (SUBJ[m.sub] || [])[1] || BOOKC[m.seat % BOOKC.length]; }
    _remove(uid) { const k = this.kids.get(uid); if (!k) return; k.gone = true; if (k.root) { this.S.remove(k.root); k.root.traverse((o) => { if (o.isMesh) { o.geometry.dispose(); } }); } if (k.book) this.S.remove(k.book); this.kids.delete(uid); }
    async _add(m) {
        const k = { m, char: m.char, seat: m.seat, uid: m.uid, loading: true }; this.kids.set(m.uid, k);
        let gl; try { gl = await this._load('g3d/c/' + gcharById(m.char).id + '.vrm'); } catch (e) { k.failed = true; return; }
        if (k.gone || this.kids.get(m.uid) !== k) return;
        const v = gl.userData.vrm; VRMUtils.rotateVRM0(v); k.v = v;
        const B = (n) => v.humanoid.getNormalizedBoneNode(n);
        v.scene.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.frustumCulled = false; } });
        // sitting with a book on the lap
        B('leftUpperLeg').rotation.x = 1.5; B('rightUpperLeg').rotation.x = 1.5; B('leftLowerLeg').rotation.x = -1.45; B('rightLowerLeg').rotation.x = -1.45;
        B('leftUpperLeg').rotation.z = 0.06; B('rightUpperLeg').rotation.z = -0.06;
        B('leftUpperArm').rotation.z = 1.2; B('rightUpperArm').rotation.z = -1.2; B('leftUpperArm').rotation.y = -0.35; B('rightUpperArm').rotation.y = 0.35;
        B('leftLowerArm').rotation.y = -1.1; B('rightLowerArm').rotation.y = 1.1; B('spine').rotation.x = 0.06; B('neck').rotation.x = 0.22;
        try { v.expressionManager.setValue('relaxed', 0.6); } catch (e) {}
        v.update(0); if (v.springBoneManager) v.springBoneManager.reset(); for (let i = 0; i < 30; i++) v.update(1 / 30);
        const [x, z, ry] = SEATS[m.seat], root = new THREE.Group(); root.add(v.scene);
        v.scene.updateMatrixWorld(true); const hp = new THREE.Vector3(); B('hips').getWorldPosition(hp);
        v.scene.position.set(-hp.x, 0.42 - hp.y + 0.1, -hp.z - 0.12);
        root.position.set(x, 0, z); root.rotation.y = ry; this.S.add(root); root.updateMatrixWorld(true); k.root = root;
        // the book: two covers, pages, and a leaf that turns
        const lh = new THREE.Vector3(), rh = new THREE.Vector3(); B('leftHand').getWorldPosition(lh); B('rightHand').getWorldPosition(rh);
        const bk = new THREE.Group(), cov = new THREE.MeshStandardMaterial({ color: this._bookC(k.m), roughness: 0.5 });
        const a = new THREE.Mesh(new THREE.BoxGeometry(0.15, 0.012, 0.21), cov); a.position.x = 0.075; a.rotation.z = -0.18; const b = a.clone(); b.position.x = -0.075; b.rotation.z = 0.18;
        const pg = new THREE.Mesh(new THREE.BoxGeometry(0.28, 0.02, 0.2), new THREE.MeshStandardMaterial({ color: '#fffaf0', roughness: 0.8 })); pg.position.y = 0.012;
        const leaf = new THREE.Group(), lp = new THREE.Mesh(new THREE.PlaneGeometry(0.13, 0.19), new THREE.MeshStandardMaterial({ color: '#fffdf6', roughness: 0.8, side: THREE.DoubleSide })); lp.rotation.x = -Math.PI / 2; lp.position.x = 0.068; leaf.add(lp); leaf.position.y = 0.024;
        bk.add(a, b, pg, leaf); bk.position.copy(lh.add(rh).multiplyScalar(0.5)).add(new THREE.Vector3(0, 0.03, 0)); bk.rotation.set(-0.7, ry, 0); bk.traverse((o) => { if (o.isMesh) o.castShadow = true; }); this.S.add(bk);
        Object.assign(k, { book: bk, leaf, B, cov, sub: k.m.sub, ph: Math.random() * 10, nextBlink: 1 + Math.random() * 3, nextLook: 2 + Math.random() * 4, look: [0, 0], lookT: [0, 0], nextPage: 3 + Math.random() * 6, page: -1, loading: false });
        this.R.shadowMap.needsUpdate = true;
    }
    // the screen position over each student's head (name tags, bubbles, reactions)
    tags() {
        const out = [], v = new THREE.Vector3(), w = this.root.clientWidth, h = this.root.clientHeight;
        this.kids.forEach((k) => {
            if (k.v) k.B('head').getWorldPosition(v); else { const [x, z] = SEATS[k.seat]; v.set(x, 1.0, z); }
            v.y += 0.28; v.project(this.C);
            out.push({ uid: k.uid, m: k.m, x: (v.x + 1) / 2 * w, y: (1 - v.y) / 2 * h, vis: v.z < 1, loading: !!k.loading });
        });
        return out;
    }
    // a friend just did something: look at them
    glance(uid) { const t = this.kids.get(uid); if (!t || !t.root) return; this.kids.forEach((k) => { if (k !== t && k.v && Math.random() < 0.6) { k.lookT = [-0.25, (Math.random() - 0.5) * 0.9]; k.nextLook = 1.8; } }); }

    _tick(dt) {
        this.T += dt; const T = this.T;
        this.kids.forEach((k) => {
            const v = k.v; if (!v) return; const ex = v.expressionManager, B = k.B;
            if (B('chest')) B('chest').rotation.x = Math.sin(T * 1.6 + k.ph) * 0.025;
            B('spine').rotation.x = 0.06 + Math.sin(T * 1.6 + k.ph + 0.4) * 0.012;
            k.nextLook -= dt;
            if (k.nextLook <= 0) { const up = Math.random() < 0.45; k.lookT = up ? [-(0.15 + Math.random() * 0.25), (Math.random() - 0.5) * 0.9] : [0, (Math.random() - 0.5) * 0.25]; k.nextLook = up ? 1.6 + Math.random() * 1.8 : 3 + Math.random() * 4; }
            const f = 1 - Math.pow(0.02, dt); k.look[0] = lerp(k.look[0], k.lookT[0], f); k.look[1] = lerp(k.look[1], k.lookT[1], f);
            B('neck').rotation.x = 0.22 + k.look[0]; B('head').rotation.y = k.look[1]; B('head').rotation.z = Math.sin(T * 0.5 + k.ph) * 0.03;
            k.nextBlink -= dt; let bl = 0; if (k.nextBlink < 0) { const q = -k.nextBlink / 0.16; bl = q < 0.5 ? q * 2 : 2 - q * 2; if (q >= 1) { k.nextBlink = 2 + Math.random() * 4; bl = 0; } }
            if (ex) { ex.setValue('blink', Math.max(0, bl)); ex.setValue('relaxed', k.look[0] < -0.1 ? 0.9 : 0.6); }
            k.nextPage -= dt; if (k.nextPage <= 0 && k.page < 0) { k.page = 0; k.nextPage = 7 + Math.random() * 7; }
            if (k.page >= 0) { k.page += dt / 0.9; const q = Math.min(1, k.page); k.leaf.rotation.z = q * q * (3 - 2 * q) * Math.PI; if (q >= 1) { k.page = -1; k.leaf.rotation.z = 0; } }
            v.update(dt);
        });
        this._wtick(dt, T);
        const D = this.P.dark; this.bulbs.forEach((s, i) => { s.material.opacity = (D ? 0.75 : 0.4) + Math.sin(T * 2.2 + i * 1.7) * 0.2; });
        const pa = this.dustG.attributes.position; for (let i = 0; i < pa.count; i++) { let y = pa.getY(i) + dt * 0.04; if (y > 2.8) y = 0.4; pa.setY(i, y); pa.setX(i, pa.getX(i) + Math.sin(T * 0.3 + i) * dt * 0.02); } pa.needsUpdate = true;
        this.ctl.update(); this._sh = (this._sh || 0) + 1; if (this._sh % 3 === 0) this.R.shadowMap.needsUpdate = true;
        if (this.comp) this.comp.render(dt); else this.R.render(this.S, this.C);
        if (this.onFrame) this.onFrame();
    }
    _wtick(dt, T) {
        const W = this.wz;
        if (this.rain) { const p = this.rain.g.attributes.position.array, sp = this.rain.sp; for (let i = 0; i < sp.length; i++) { const d = sp[i] * dt, o = i * 6; p[o + 1] -= d; p[o + 4] -= d; if (p[o + 4] < W.y0) { const L = p[o + 1] - p[o + 4], y = W.y1 + Math.random() * 0.3; p[o + 1] = y; p[o + 4] = y - L; } } this.rain.g.attributes.position.needsUpdate = true; }
        if (this.glassU) this.glassU.t.value = T;
        if (this.nextBolt != null) { // lightning now and then
            this.nextBolt -= dt; if (this.nextBolt <= 0) { this.bolt = 0; this.nextBolt = 9 + Math.random() * 16; if (this.onBolt) this.onBolt(); }
            if (this.bolt >= 0) { const b = (this.bolt += dt), f = b < 0.07 ? 1 : b < 0.15 ? 0.15 : b < 0.24 ? 0.8 : Math.max(0, 1 - (b - 0.24) / 0.45) * 0.5; this.skyM.color.setScalar(1 + f * 2.4); this.wl.intensity = this.P.spot[1] * (1 + f * 7); if (b > 0.7) { this.bolt = -1; this.skyM.color.setScalar(1); this.wl.intensity = this.P.spot[1]; } }
        }
        if (this.snow) { const p = this.snow.g.attributes.position, sp = this.snow.sp, ph = this.snow.ph; for (let i = 0; i < p.count; i++) { let y = p.getY(i) - sp[i] * dt; if (y < W.y0) y = W.y1 + Math.random() * 0.2; p.setY(i, y); p.setX(i, p.getX(i) + Math.sin(T * 0.9 + ph[i]) * dt * 0.12); } p.needsUpdate = true; }
        this.steam.forEach((s) => { const q = (T * 0.3 + s.ph) % 1; s.sp.position.set(s.x + Math.sin(q * 6 + s.ph * 9) * 0.025, s.y + q * 0.3, s.z); s.sp.material.opacity = Math.sin(q * Math.PI) * 0.3; s.sp.scale.setScalar(0.05 + q * 0.12); });
    }
    start(active) {
        this._active = active; let last = performance.now();
        const loop = (t) => { this._raf = requestAnimationFrame(loop); if (document.hidden || (this._active && !this._active())) { last = t; return; } const dt = Math.min(0.05, (t - last) / 1000); last = t; this._tick(dt); };
        this._raf = requestAnimationFrame(loop);
    }
    step(dt) { this._tick(dt); }
    dispose() {
        cancelAnimationFrame(this._raf); if (this._ro) this._ro.disconnect(); clearTimeout(this._ar);
        this.kids.forEach((k, uid) => this._remove(uid)); this.S.traverse((o) => { if (o.geometry) o.geometry.dispose(); if (o.material) [].concat(o.material).forEach((m) => { if (m.map) m.map.dispose(); m.dispose(); }); });
        this.R.dispose(); if (this.R.domElement.parentNode) this.R.domElement.remove();
    }
}
