// تجمع دراسي: the 3D room. A cosy cut-away corner room (a big window with the city outside, sunset by day and stars by
// night, string lights, shelves, lamps, plants, a rug) with a sofa, two armchairs and two chairs round a low table. The
// students are 3D anime characters (VRoid sample models, CC0) sitting with a book: they breathe, blink, look up now and
// then (at the camera or a friend), turn a page, and their hair moves. Furniture: KayKit Furniture Bits (CC0).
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
const lerp = (a, b, k) => a + (b - a) * k;
const cvs = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };

export class Gather3D {
    constructor(root, opt = {}) {
        this.root = root; this.base = opt.base || '';
        const mobile = /Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent);
        this.q = (navigator.hardwareConcurrency || 4) <= 4 || (navigator.deviceMemory || 4) <= 3 ? 'low' : mobile ? 'med' : 'high';
        const h = new Date().getHours() + new Date().getMinutes() / 60; this.night = opt.night != null ? opt.night : (h < 5.5 || h > 18.5);
        const R = this.R = new THREE.WebGLRenderer({ antialias: this.q !== 'high', powerPreference: 'high-performance' });
        R.setPixelRatio(Math.min(window.devicePixelRatio || 1, this.q === 'low' ? 1.25 : this.q === 'med' ? 1.75 : 2));
        R.toneMapping = THREE.ACESFilmicToneMapping; R.toneMappingExposure = this.night ? 0.85 : 0.82; R.outputColorSpace = THREE.SRGBColorSpace;
        R.shadowMap.enabled = this.q !== 'low'; R.shadowMap.type = THREE.PCFSoftShadowMap; R.shadowMap.autoUpdate = false;
        R.domElement.className = 'gt-canvas'; root.appendChild(R.domElement);
        const S = this.S = new THREE.Scene();
        S.environment = new THREE.PMREMGenerator(R).fromScene(new RoomEnvironment(), 0.04).texture; S.environmentIntensity = this.night ? 0.2 : 0.3;
        const bg = cvs(4, 256), g = bg.getContext('2d'), gr = g.createLinearGradient(0, 0, 0, 256);
        if (this.night) { gr.addColorStop(0, '#2a2046'); gr.addColorStop(1, '#0f0b1c'); } else { gr.addColorStop(0, '#ffd9c2'); gr.addColorStop(1, '#f3b9a8'); }
        g.fillStyle = gr; g.fillRect(0, 0, 4, 256); S.background = new THREE.CanvasTexture(bg); S.background.colorSpace = THREE.SRGBColorSpace;
        this.C = new THREE.PerspectiveCamera(40, 1, 0.1, 100);
        this.ctl = new OrbitControls(this.C, R.domElement);
        Object.assign(this.ctl, { enableDamping: true, dampingFactor: 0.07, enablePan: false, minDistance: 2.6, maxDistance: 15, minPolarAngle: 0.35, maxPolarAngle: 1.32, minAzimuthAngle: -0.35, maxAzimuthAngle: 1.4, autoRotate: true, autoRotateSpeed: 0.18 });
        R.domElement.addEventListener('pointerdown', () => { this.ctl.autoRotate = false; clearTimeout(this._ar); this._ar = setTimeout(() => { this.ctl.autoRotate = true; }, 12000); });
        this.L = new GLTFLoader(); this.L.register((p) => new VRMLoaderPlugin(p));
        this.kids = new Map(); this.T = 0; this.bulbs = [];
        this._room(); this._lights(); this._dust();
        this.ready = this._furniture();
        if (this.q !== 'low') {
            const comp = this.comp = new EffectComposer(R); comp.addPass(new RenderPass(S, this.C));
            this.bloom = new UnrealBloomPass(new THREE.Vector2(256, 256), this.night ? 0.5 : 0.12, 0.4, 0.9); comp.addPass(this.bloom); comp.addPass(new OutputPass());
        }
        this.resize(); this._ro = new ResizeObserver(() => this.resize()); this._ro.observe(root);
    }
    _load(u) { return new Promise((ok, no) => this.L.load(this.base + u, ok, undefined, no)); }

    // ----- the room: a cut-away corner on a thick base -----
    _room() {
        const S = this.S, N = this.night, std = (c, r = 0.7, o = {}) => new THREE.MeshStandardMaterial(Object.assign({ color: c, roughness: r }, o));
        const ct = (c, rep) => { const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; if (rep) { t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(...rep); } return t; };
        const add = (m, cast = true) => { m.castShadow = cast; m.receiveShadow = true; S.add(m); return m; };
        const box = (w, h, d, mat, x, y, z, cast = true) => { const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mat); m.position.set(x, y, z); return add(m, cast); };
        const RW = 7.2, RD = 6.0, WH = 3.4, X0 = -RW / 2, Z0 = -RD / 2; this.dim = { X0, Z0, RW, RD };
        { // oak floor planks
            const c = cvs(1024, 1024), g = c.getContext('2d'); let s = 7; const r = () => (s = (s * 16807) % 2147483647) / 2147483647;
            for (let i = 0; i < 16; i++) { const y = i * 64; g.fillStyle = `hsl(${28 + r() * 5}, ${42 + r() * 10}%, ${58 + r() * 9}%)`; g.fillRect(0, y, 1024, 64); for (let k = 0; k < 40; k++) { g.strokeStyle = `rgba(120,70,30,${0.05 + r() * 0.08})`; g.lineWidth = 1 + r() * 2; g.beginPath(); const yy = y + r() * 64; g.moveTo(0, yy); g.bezierCurveTo(300, yy + (r() - 0.5) * 6, 700, yy + (r() - 0.5) * 6, 1024, yy); g.stroke(); } g.fillStyle = 'rgba(90,50,20,.45)'; g.fillRect(0, y, 1024, 2); g.fillRect(r() * 1024, y, 2, 64); }
            const fl = new THREE.Mesh(new THREE.BoxGeometry(RW, 0.3, RD), [std('#c79a6c'), std('#c79a6c'), std('#ffffff', 0.55, { map: ct(c, [2, 2]) }), std('#8a5a38'), std('#a8764c'), std('#a8764c')]); fl.position.set(0, -0.15, 0); add(fl, false);
            box(RW + 0.02, 0.5, RD + 0.02, std(N ? '#3a2d4a' : '#e8a98e', 0.8), 0, -0.55, 0, false);
        }
        const wallM = std(N ? '#c7b6d8' : '#f6e6d6', 0.9), trimM = std('#ffffff', 0.5), wain = std(N ? '#9d88b5' : '#e9cdb4', 0.8);
        const WX = 0.6, WW = 3.0, WB = 0.95, WT = 2.75; this.win = { WX, Z0 };
        box(WX - WW / 2 - X0, WH, 0.22, wallM, (X0 + WX - WW / 2) / 2, WH / 2, Z0 - 0.11, false);
        box(RW / 2 - (WX + WW / 2), WH, 0.22, wallM, (WX + WW / 2 + RW / 2) / 2, WH / 2, Z0 - 0.11, false);
        box(WW, WB, 0.22, wallM, WX, WB / 2, Z0 - 0.11, false); box(WW, WH - WT, 0.22, wallM, WX, (WT + WH) / 2, Z0 - 0.11, false);
        box(0.22, WH, RD + 0.22, wallM, X0 - 0.11, WH / 2, -0.11, false);
        box(RW, 0.9, 0.04, wain, 0, 0.45, Z0 + 0.02, false); box(0.04, 0.9, RD, wain, X0 + 0.02, 0.45, 0, false);
        box(RW, 0.06, 0.07, trimM, 0, 0.92, Z0 + 0.04, false); box(0.07, 0.06, RD, trimM, X0 + 0.04, 0.92, 0, false);
        // window: frame, cross, sill, the city outside, curtains
        [[WW + 0.16, 0.1, WX, WT + 0.05], [WW + 0.16, 0.1, WX, WB - 0.05], [0.1, WT - WB, WX - WW / 2 - 0.03, (WT + WB) / 2], [0.1, WT - WB, WX + WW / 2 + 0.03, (WT + WB) / 2], [0.05, WT - WB, WX, (WT + WB) / 2], [WW, 0.05, WX, (WT + WB) / 2 + 0.25]].forEach(([w, hh, x, y]) => box(w, hh, 0.12, trimM, x, y, Z0 + 0.02, false));
        box(WW + 0.4, 0.07, 0.35, trimM, WX, WB - 0.02, Z0 + 0.12);
        const c = cvs(1024, 640), g = c.getContext('2d'), gr = g.createLinearGradient(0, 0, 0, 640);
        if (N) { gr.addColorStop(0, '#0b1240'); gr.addColorStop(0.7, '#3a2a6e'); gr.addColorStop(1, '#a55a8a'); } else { gr.addColorStop(0, '#6a8fe0'); gr.addColorStop(0.45, '#f5a6b0'); gr.addColorStop(0.8, '#ffc98a'); gr.addColorStop(1, '#ffe3b0'); }
        g.fillStyle = gr; g.fillRect(0, 0, 1024, 640);
        let s2 = 3; const r2 = () => (s2 = (s2 * 16807) % 2147483647) / 2147483647;
        if (N) { for (let i = 0; i < 160; i++) { g.fillStyle = `rgba(255,255,255,${r2() * 0.9})`; g.fillRect(r2() * 1024, r2() * 420, 2, 2); } g.fillStyle = '#fff7dc'; g.beginPath(); g.arc(760, 150, 48, 0, 7); g.fill(); g.fillStyle = '#0b1240'; g.beginPath(); g.arc(785, 135, 44, 0, 7); g.fill(); }
        else { g.fillStyle = 'rgba(255,240,210,.95)'; g.beginPath(); g.arc(700, 470, 70, 0, 7); g.fill(); g.fillStyle = 'rgba(255,255,255,.75)'; [[120, 150], [380, 110], [820, 220]].forEach(([x, y]) => { for (let k = 0; k < 6; k++) { g.beginPath(); g.arc(x + k * 34, y + Math.sin(k) * 10, 30 + (k % 3) * 8, 0, 7); g.fill(); } }); }
        for (let i = 0; i < 26; i++) { const w = 26 + r2() * 40, hh = 60 + r2() * 170; g.fillStyle = N ? 'rgba(10,10,30,.95)' : 'rgba(140,90,120,.55)'; g.fillRect(i * 40, 640 - hh, w, hh); if (N) { g.fillStyle = 'rgba(255,215,140,.85)'; for (let k = 0; k < 8; k++) g.fillRect(i * 40 + 4 + r2() * (w - 10), 640 - hh + 8 + r2() * (hh - 16), 4, 5); } }
        const v = new THREE.Mesh(new THREE.PlaneGeometry(WW, WT - WB), new THREE.MeshBasicMaterial({ map: ct(c), toneMapped: false })); v.position.set(WX, (WT + WB) / 2, Z0 - 0.15); S.add(v);
        [-1, 1].forEach((sd) => { const gg = new THREE.PlaneGeometry(0.7, 2.5, 24, 1), p = gg.attributes.position; for (let i = 0; i < p.count; i++) p.setZ(i, Math.sin(p.getX(i) * 26) * 0.05); gg.computeVertexNormals(); const cu = new THREE.Mesh(gg, std(N ? '#8e7ac9' : '#f4a7a3', 0.9, { side: THREE.DoubleSide })); cu.position.set(WX + sd * (WW / 2 + 0.25), 1.75, Z0 + 0.12); add(cu); });
        box(WW + 1.6, 0.04, 0.04, std('#c9a56e', 0.3, { metalness: 0.8 }), WX, 3.0, Z0 + 0.15, false);
        // the room's clock above the window: the shared timer
        this.clockC = cvs(512, 160); this.clockT = ct(this.clockC); this.setClock('', '');
        const ck = new THREE.Mesh(new THREE.PlaneGeometry(1.5, 0.47), new THREE.MeshBasicMaterial({ map: this.clockT, transparent: true, toneMapped: false })); ck.position.set(WX, 3.13, Z0 + 0.05); S.add(ck);
        // string lights along the top of both walls
        const pts = []; for (let i = 0; i <= 22; i++) { const u = i / 22; pts.push(u < 0.45 ? new THREE.Vector3(X0 + 0.15, 2.93 - Math.sin(u / 0.45 * Math.PI * 2) * 0.08, RD / 2 - 0.4 - (u / 0.45) * (RD - 0.55)) : new THREE.Vector3(X0 + 0.15 + (u - 0.45) / 0.55 * (RW - 0.5), 2.95 - Math.abs(Math.sin((u - 0.45) / 0.55 * Math.PI * 3)) * 0.16, Z0 + 0.15)); }
        const gc = cvs(64, 64), gx = gc.getContext('2d'), rr = gx.createRadialGradient(32, 32, 0, 32, 32, 32); rr.addColorStop(0, 'rgba(255,220,150,1)'); rr.addColorStop(1, 'rgba(255,200,120,0)'); gx.fillStyle = rr; gx.fillRect(0, 0, 64, 64); const gt = ct(gc);
        pts.forEach((p, i) => { const b = new THREE.Mesh(new THREE.SphereGeometry(0.04, 10, 8), new THREE.MeshBasicMaterial({ color: ['#ffe7a8', '#ffc0d0', '#c8e6ff'][i % 3], toneMapped: false })); b.position.copy(p); S.add(b); const sp = new THREE.Sprite(new THREE.SpriteMaterial({ map: gt, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, opacity: N ? 0.9 : 0.5 })); sp.scale.setScalar(0.5); sp.position.copy(p); S.add(sp); this.bulbs.push(sp); });
        S.add(new THREE.Line(new THREE.BufferGeometry().setFromPoints(pts), new THREE.LineBasicMaterial({ color: '#4a3a30' })));
    }
    async _furniture() {
        const put = async (name, x, z, ry = 0, y = 0, s = 0.66) => { try { const o = (await this._load('g3d/f/' + name + '.gltf')).scene; o.scale.setScalar(s); o.position.set(x, y, z); o.rotation.y = ry; o.traverse((m) => { if (m.isMesh) { m.castShadow = true; m.receiveShadow = true; m.material.envMapIntensity = 0.6; } }); this.S.add(o); } catch (e) { /* one piece missing: the room still opens */ } };
        await Promise.all([
            put('rug_oval_A', 0.5, 0.35, 0, 0.005, 0.9), put('couch_pillows', 0.55, -2.0, 0), put('armchair_pillows', -1.9, 0.6, Math.PI / 2), put('armchair_pillows', 2.75, 0.5, -Math.PI / 2),
            put('table_low', 0.5, 0.35, 0), put('book_set', 0.15, 0.25, 0.4, 0.34), put('cactus_small_A', 0.95, 0.5, 0, 0.34), put('book_single', 0.7, 0.05, -0.3, 0.34),
            put('chair_A_wood', 0.0, 1.62, Math.PI), put('chair_A_wood', 1.1, 1.62, Math.PI),
            put('cabinet_medium_decorated', -3.15, -1.0, Math.PI / 2), put('lamp_table', -3.15, -0.35, 0, 1.21), put('lamp_standing', -2.9, -2.6, 0), put('cactus_medium_A', 2.9, -2.55, 0),
            put('shelf_B_large_decorated', -3.43, 1.6, Math.PI / 2, 1.75), put('pictureframe_large_A', -2.4, -2.9, 0, 1.55), put('pictureframe_medium', 2.6, -2.9, 0, 1.75), put('pictureframe_small_B', 3.15, -2.9, 0, 1.45),
            put('shelf_A_small', -3.43, -1.0, Math.PI / 2, 2.2), put('pillow_A', -1.85, 0.25, 0.3, 0.45), put('cactus_small_B', 2.55, -2.35, 0, 0.0),
        ]);
        this.R.shadowMap.needsUpdate = true;
    }
    _lights() {
        const S = this.S, N = this.night, { WX, Z0 } = this.win;
        S.add(new THREE.HemisphereLight(N ? 0x8f8cff : 0xfff1e6, N ? 0x3a2a40 : 0xb08a7a, N ? 0.3 : 0.4));
        const sun = new THREE.DirectionalLight(N ? 0x9fb4ff : 0xffd2a0, N ? 0.9 : 2.6); sun.position.set(N ? -6 : 5, 9, N ? 8 : 6);
        sun.castShadow = this.q !== 'low'; sun.shadow.mapSize.set(this.q === 'high' ? 2048 : 1024, this.q === 'high' ? 2048 : 1024); Object.assign(sun.shadow.camera, { left: -6, right: 6, top: 6, bottom: -6 }); sun.shadow.radius = 6; sun.shadow.bias = -0.0005; S.add(sun);
        const wl = new THREE.SpotLight(N ? 0x8f9cff : 0xffb98a, N ? 18 : 30, 12, 0.7, 0.8, 1.4); wl.position.set(WX, 2.3, Z0 - 0.6); wl.target.position.set(WX, 0, 0.8); S.add(wl, wl.target);
        const l1 = new THREE.PointLight(0xffc27a, N ? 6 : 3, 7, 1.6); l1.position.set(-2.9, 1.95, -2.6); S.add(l1);
        const l2 = new THREE.PointLight(0xffc27a, N ? 3 : 1.5, 5, 1.6); l2.position.set(-3.1, 1.6, -0.35); S.add(l2);
    }
    _dust() {
        const { WX, Z0 } = this.win, n = 80, g = new THREE.BufferGeometry(), a = new Float32Array(n * 3);
        for (let i = 0; i < n; i++) a.set([WX + (Math.random() - 0.5) * 2.6, 0.4 + Math.random() * 2.4, Z0 + 0.3 + Math.random() * 3], i * 3);
        g.setAttribute('position', new THREE.BufferAttribute(a, 3)); this.dustG = g;
        this.S.add(new THREE.Points(g, new THREE.PointsMaterial({ color: this.night ? '#b9c4ff' : '#ffe6c0', size: 0.025, transparent: true, opacity: 0.7, depthWrite: false, blending: THREE.AdditiveBlending })));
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
        this.kids.forEach((k, uid) => { const m = want.get(uid); if (!m || m.char !== k.char || m.seat !== k.seat) { this._remove(uid); } else k.m = m; });
        want.forEach((m, uid) => { if (!this.kids.has(uid)) this._add(m); });
    }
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
        const bk = new THREE.Group(), cov = new THREE.MeshStandardMaterial({ color: BOOKC[m.seat % BOOKC.length], roughness: 0.5 });
        const a = new THREE.Mesh(new THREE.BoxGeometry(0.15, 0.012, 0.21), cov); a.position.x = 0.075; a.rotation.z = -0.18; const b = a.clone(); b.position.x = -0.075; b.rotation.z = 0.18;
        const pg = new THREE.Mesh(new THREE.BoxGeometry(0.28, 0.02, 0.2), new THREE.MeshStandardMaterial({ color: '#fffaf0', roughness: 0.8 })); pg.position.y = 0.012;
        const leaf = new THREE.Group(), lp = new THREE.Mesh(new THREE.PlaneGeometry(0.13, 0.19), new THREE.MeshStandardMaterial({ color: '#fffdf6', roughness: 0.8, side: THREE.DoubleSide })); lp.rotation.x = -Math.PI / 2; lp.position.x = 0.068; leaf.add(lp); leaf.position.y = 0.024;
        bk.add(a, b, pg, leaf); bk.position.copy(lh.add(rh).multiplyScalar(0.5)).add(new THREE.Vector3(0, 0.03, 0)); bk.rotation.set(-0.7, ry, 0); bk.traverse((o) => { if (o.isMesh) o.castShadow = true; }); this.S.add(bk);
        Object.assign(k, { book: bk, leaf, B, ph: Math.random() * 10, nextBlink: 1 + Math.random() * 3, nextLook: 2 + Math.random() * 4, look: [0, 0], lookT: [0, 0], nextPage: 3 + Math.random() * 6, page: -1, loading: false });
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
        const N = this.night; this.bulbs.forEach((s, i) => { s.material.opacity = (N ? 0.75 : 0.4) + Math.sin(T * 2.2 + i * 1.7) * 0.2; });
        const pa = this.dustG.attributes.position; for (let i = 0; i < pa.count; i++) { let y = pa.getY(i) + dt * 0.04; if (y > 2.8) y = 0.4; pa.setY(i, y); pa.setX(i, pa.getX(i) + Math.sin(T * 0.3 + i) * dt * 0.02); } pa.needsUpdate = true;
        this.ctl.update(); this._sh = (this._sh || 0) + 1; if (this._sh % 3 === 0) this.R.shadowMap.needsUpdate = true;
        if (this.comp) this.comp.render(dt); else this.R.render(this.S, this.C);
        if (this.onFrame) this.onFrame();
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
