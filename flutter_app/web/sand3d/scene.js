// الساعة الرملية 3D: a glass hourglass in a turned walnut frame, with real-looking sand that pours.
// Each turn of the glass is one round of study (30 minutes). The sand's volume is kept: what leaves the top
// bulb is what piles in the bottom one, so the cone under the stream grows and the dip on top sinks as in a
// real glass. Turning the glass (a button, or turning the phone upside down) flips it with a smooth spin.
// Rounds studied in a row are kept as little gold grains in a dish beside it.
// API: setRound(p, n) (p: 0..1 of this round, n: rounds done in a row), flip(), done(), setInset(px), start().
import * as THREE from 'three';
import { RoomEnvironment } from '../js/vendor/RoomEnvironment.js';

const clamp01 = (x) => (x < 0 ? 0 : x > 1 ? 1 : x);
const lerp = (a, b, t) => a + (b - a) * t;
const TAU = Math.PI * 2;
const ease = (t) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2);
function canvas(w, h) { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; }
function rng(seed) {
    let a = seed >>> 0;
    return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}

// the glass's inside radius at height y (0 = neck, 1 = the end of a bulb), the same for both bulbs
const PROF = [[0, 0.05], [0.05, 0.07], [0.12, 0.16], [0.25, 0.34], [0.42, 0.5], [0.6, 0.57], [0.76, 0.55], [0.88, 0.46], [0.96, 0.3], [1, 0.16]];
function rAt(y) {
    y = clamp01(y);
    for (let i = 1; i < PROF.length; i++) if (y <= PROF[i][0]) { const [y0, r0] = PROF[i - 1], [y1, r1] = PROF[i]; return lerp(r0, r1, (y - y0) / (y1 - y0)); }
    return PROF[PROF.length - 1][1];
}
const H = 1.0; // a bulb's height
// sand volume in a bulb from its end up to height h (measured from the end): a table for fast lookup
const VT = [];
{ let v = 0; const n = 400; VT.push([0, 0]); for (let i = 1; i <= n; i++) { const h = i / n; const r = rAt(1 - h + 0.5 / n) * 0.96; v += Math.PI * r * r / n; VT.push([h, v]); } }
const VMAX = VT[VT.length - 1][1];
function hOfV(v) { for (let i = 1; i < VT.length; i++) if (VT[i][1] >= v) { const [h0, v0] = VT[i - 1], [h1, v1] = VT[i]; return lerp(h0, h1, (v - v0) / Math.max(1e-9, v1 - v0)); } return 1; }
const SAND = VMAX * 0.62; // how much sand there is

function woodCanvas(n = 1024, dark = false) {
    const c = canvas(n, n), x = c.getContext('2d'), r = rng(dark ? 9 : 3);
    x.fillStyle = dark ? '#2a170c' : '#3b2314'; x.fillRect(0, 0, n, n);
    for (let y = 0; y < n; y += 1) {
        const v = Math.sin(y * 0.05 + Math.sin(y * 0.011) * 4) * 0.5 + 0.5;
        x.fillStyle = `rgba(${90 + v * 50},${50 + v * 30},${25 + v * 15},${dark ? 0.25 : 0.35})`; x.fillRect(0, y, n, 1);
    }
    for (let i = 0; i < 260; i++) { x.strokeStyle = `rgba(20,10,5,${0.05 + r() * 0.12})`; x.lineWidth = 1 + r() * 2; const y = r() * n; x.beginPath(); x.moveTo(0, y); for (let X = 0; X <= n; X += 32) x.lineTo(X, y + Math.sin(X * 0.01 + i) * 6); x.stroke(); }
    return c;
}
function sandCanvas(n = 512) {
    const c = canvas(n, n), x = c.getContext('2d'), r = rng(21);
    x.fillStyle = '#d9ad66'; x.fillRect(0, 0, n, n);
    for (let i = 0; i < 26000; i++) { const k = r(); x.fillStyle = k < 0.5 ? `rgba(255,236,190,${r() * 0.5})` : k < 0.85 ? `rgba(150,100,45,${r() * 0.5})` : `rgba(90,60,30,${r() * 0.6})`; x.fillRect(r() * n, r() * n, 1 + r() * 1.5, 1 + r() * 1.5); }
    return c;
}

export class Hourglass {
    constructor(el) {
        this.el = el;
        const R = this.renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
        this.dpr = Math.min(window.devicePixelRatio || 1, 2);
        R.setPixelRatio(this.dpr);
        R.toneMapping = THREE.ACESFilmicToneMapping; R.toneMappingExposure = 0.85;
        R.outputColorSpace = THREE.SRGBColorSpace;
        R.shadowMap.enabled = true; R.shadowMap.type = THREE.PCFSoftShadowMap;
        el.appendChild(R.domElement);
        this.scene = new THREE.Scene();
        this.scene.background = new THREE.Color(0x0e0805);
        this.camera = new THREE.PerspectiveCamera(32, 1, 0.1, 60);
        this.clock = new THREE.Clock();
        this.time = 0; this.p = 0; this.shown = 0; this.n = 0; this.inset = 0;
        this.flipT = -10; this.up = 1; // which bulb is on top: 1 = A, -1 = B
        this.ready = this._build();
    }

    async _build() {
        const pm = new THREE.PMREMGenerator(this.renderer);
        this.scene.environment = pm.fromScene(new RoomEnvironment(), 0.03).texture;
        this.scene.environmentIntensity = 0.6;
        this._desk();
        this._glass();
        this._lights();
        this._resize();
        new ResizeObserver(() => this._resize()).observe(this.el);
    }

    _lights() {
        const key = new THREE.DirectionalLight(0xffe2b8, 2.4);
        key.position.set(-2.5, 5, 2.2); key.castShadow = true;
        key.shadow.mapSize.set(1024, 1024); key.shadow.radius = 5; key.shadow.bias = -0.0005;
        const sc = key.shadow.camera; sc.left = sc.bottom = -2.5; sc.right = sc.top = 2.5; sc.near = 1; sc.far = 12;
        this.scene.add(key);
        this.scene.add(new THREE.HemisphereLight(0xfff1dc, 0x2a1a0c, 0.3));
        const rim = new THREE.SpotLight(0xffb36a, 14, 10, 0.5, 0.7, 1.5);
        rim.position.set(2.4, 3.2, -2.4); rim.target.position.set(0, 1, 0);
        this.scene.add(rim, rim.target);
    }

    _desk() {
        const wood = new THREE.CanvasTexture(woodCanvas()); wood.colorSpace = THREE.SRGBColorSpace; wood.wrapS = wood.wrapT = THREE.RepeatWrapping; wood.repeat.set(2, 2); wood.anisotropy = 8;
        const desk = new THREE.Mesh(new THREE.PlaneGeometry(16, 16).rotateX(-Math.PI / 2), new THREE.MeshStandardMaterial({ map: wood, roughness: 0.5 }));
        desk.receiveShadow = true; this.scene.add(desk);
        // a small brass dish for the gold grains of the rounds in a row
        const brass = new THREE.MeshPhysicalMaterial({ color: 0xc9a465, metalness: 1, roughness: 0.3, clearcoat: 0.4 });
        const dish = new THREE.Mesh(new THREE.LatheGeometry([[0, 0], [0.42, 0], [0.5, 0.02], [0.56, 0.1], [0.53, 0.11], [0.46, 0.04], [0, 0.03]].map(([a, b]) => new THREE.Vector2(a, b)), 64), brass);
        dish.position.set(1.35, 0, 0.55); dish.castShadow = dish.receiveShadow = true; this.scene.add(dish);
        this.dish = dish;
        this.grains = new THREE.Group(); this.grains.position.copy(dish.position); this.scene.add(this.grains);
        this.grainMat = new THREE.MeshPhysicalMaterial({ color: 0xffc94a, metalness: 1, roughness: 0.18, emissive: 0x5a3600, emissiveIntensity: 0.6 });
    }

    _glass() {
        const G = this.group = new THREE.Group(); this.scene.add(G);
        const holder = this.holder = new THREE.Group(); holder.position.y = 1.32; G.add(holder);
        const wt = new THREE.CanvasTexture(woodCanvas(512, true)); wt.colorSpace = THREE.SRGBColorSpace; wt.wrapS = wt.wrapT = THREE.RepeatWrapping;
        const walnut = new THREE.MeshPhysicalMaterial({ map: wt, roughness: 0.35, clearcoat: 0.6, clearcoatRoughness: 0.3, color: 0xb08a6a });
        // the two caps: turned discs with a bead
        const cap = [[0, 0], [0.78, 0], [0.82, 0.03], [0.82, 0.09], [0.76, 0.12], [0.72, 0.16], [0, 0.16]].map(([a, b]) => new THREE.Vector2(a, b));
        for (const s of [1, -1]) {
            const m = new THREE.Mesh(new THREE.LatheGeometry(cap, 64), walnut);
            m.scale.y = s; m.position.y = -s * (H + 0.2); m.castShadow = m.receiveShadow = true; holder.add(m);
        }
        // three turned posts
        const post = [];
        for (let i = 0; i <= 24; i++) { const t = i / 24, y = lerp(-H - 0.05, H + 0.05, t); post.push(new THREE.Vector2(0.045 + 0.018 * Math.cos(t * TAU * 3) + (Math.abs(t - 0.5) > 0.42 ? 0.02 : 0), y)); }
        for (let k = 0; k < 3; k++) {
            const m = new THREE.Mesh(new THREE.LatheGeometry(post, 16), walnut), a = k / 3 * TAU + 0.5;
            m.position.set(Math.cos(a) * 0.68, 0, Math.sin(a) * 0.68); m.castShadow = true; holder.add(m);
        }
        // the glass: both bulbs in one turned shape, a little thicker than the sand inside
        const gp = [];
        for (let i = PROF.length - 1; i >= 0; i--) gp.push(new THREE.Vector2(PROF[i][1] + 0.025, -PROF[i][0] * H - 0.0));
        for (let i = 1; i < PROF.length; i++) gp.push(new THREE.Vector2(PROF[i][1] + 0.025, PROF[i][0] * H));
        const gg = new THREE.LatheGeometry(gp.map((v) => v.clone()), 96);
        const glass = new THREE.Mesh(gg, new THREE.MeshPhysicalMaterial({ color: 0xffffff, metalness: 0, roughness: 0.03, transmission: 1, thickness: 0.06, ior: 1.45, transparent: true, opacity: 1, clearcoat: 1, envMapIntensity: 1.4, side: THREE.DoubleSide, depthWrite: false }));
        glass.renderOrder = 5; holder.add(glass);
        // sand
        const st = new THREE.CanvasTexture(sandCanvas()); st.colorSpace = THREE.SRGBColorSpace; st.wrapS = st.wrapT = THREE.RepeatWrapping; st.repeat.set(3, 2);
        this.sandMat = new THREE.MeshStandardMaterial({ map: st, roughness: 0.95, color: 0xffffff });
        this.sandA = new THREE.Mesh(new THREE.BufferGeometry(), this.sandMat); this.sandB = new THREE.Mesh(new THREE.BufferGeometry(), this.sandMat);
        for (const m of [this.sandA, this.sandB]) { m.castShadow = false; m.receiveShadow = true; holder.add(m); }
        // the stream: a thin falling thread with grains running down it
        this.streamU = { uTime: { value: 0 }, uK: { value: 0 } };
        const sm = new THREE.ShaderMaterial({
            uniforms: this.streamU, transparent: true,
            vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
            fragmentShader: `uniform float uTime; uniform float uK; varying vec2 vUv;
              float h(vec2 p){ return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
              void main(){ vec2 g = vec2(vUv.x * 6.0, vUv.y * 90.0 + uTime * 70.0); float n = h(floor(g));
                vec3 c = mix(vec3(0.62, 0.42, 0.2), vec3(0.95, 0.78, 0.5), n);
                float a = uK * (0.75 + 0.25 * n); gl_FragColor = vec4(c, a);
                #include <colorspace_fragment>
              }`,
        });
        this.stream = new THREE.Mesh(new THREE.CylinderGeometry(0.012, 0.016, 1, 8, 1, true), sm);
        holder.add(this.stream);
        // grains bouncing off the cone
        const N = 70, sd = new Float32Array(N * 4); for (let i = 0; i < N * 4; i++) sd[i] = Math.random();
        const pg = new THREE.BufferGeometry(); pg.setAttribute('position', new THREE.BufferAttribute(new Float32Array(N * 3), 3)); pg.setAttribute('aR', new THREE.BufferAttribute(sd, 4));
        this.puffU = { uTime: this.streamU.uTime, uK: this.streamU.uK, uPx: { value: 1 } };
        this.puff = new THREE.Points(pg, new THREE.ShaderMaterial({
            uniforms: this.puffU, transparent: true, depthWrite: false,
            vertexShader: `attribute vec4 aR; uniform float uTime; uniform float uPx; varying float vA;
              void main(){ float t = fract(uTime * (1.4 + aR.z) + aR.w); float a = aR.x * 6.2831; float s = 0.03 + aR.y * 0.07;
                vec3 p = vec3(cos(a) * s * t, (0.06 * t - 0.12 * t * t) * (0.4 + aR.z), sin(a) * s * t);
                vA = 1.0 - t; vec4 mv = modelViewMatrix * vec4(p, 1.0); gl_PointSize = (1.2 + aR.z * 1.6) * uPx / -mv.z; gl_Position = projectionMatrix * mv; }`,
            fragmentShader: 'uniform float uK; varying float vA; void main(){ vec2 q = gl_PointCoord - 0.5; if (dot(q, q) > 0.25) discard; gl_FragColor = vec4(vec3(0.86, 0.66, 0.36) * 0.9, vA * uK); }',
        }));
        this.puff.frustumCulled = false; holder.add(this.puff);
        this._sand(0, 1);
    }

    // a lathe of sand: in a bulb (dir = +1 for the top bulb, -1 for the bottom), height h from the bulb's end,
    // with a dip (the top, emptying from the middle) or a cone (the bottom, the pile under the stream)
    _lathe(h, top, pile) {
        const pts = [], n = 22;
        if (h < 0.004) return new THREE.BufferGeometry();
        // from the axis on the floor (the bulb's end), out along the wall, up to the surface
        pts.push(new THREE.Vector2(0.0001, 0));
        for (let i = 0; i <= n; i++) { const y = (i / n) * h; pts.push(new THREE.Vector2(rAt(1 - y) * 0.97, y)); }
        const R = rAt(1 - h) * 0.97;
        for (let i = 1; i <= 10; i++) {
            const t = i / 10, r = R * (1 - t);
            // the top's surface sinks to a funnel in the middle; the bottom heaps into a cone
            const dy = top ? -pile * Math.pow(t, 1.6) : pile * Math.pow(t, 0.9);
            pts.push(new THREE.Vector2(Math.max(0.0001, r), Math.max(0, h + dy)));
        }
        const g = new THREE.LatheGeometry(pts, 48);
        g.computeVertexNormals();
        return g;
    }
    _sand(f, dir) {
        // f: how much has run down; volumes are kept
        const vt = SAND * (1 - f), vb = SAND * f;
        const ht = hOfV(vt), hb = hOfV(vb);
        // near the end, the funnel at the top is as deep as what is left
        const dip = Math.min(0.16, ht * 0.9) * clamp01(f * 8);
        const cone = Math.min(0.22, 0.05 + hb * 0.5) * clamp01(f * 30);
        const A = this.sandA, B = this.sandB;
        A.geometry.dispose(); B.geometry.dispose();
        A.geometry = this._lathe(ht, true, dip); B.geometry = this._lathe(hb + (f > 0 ? 0 : 0), false, cone);
        // the top bulb's sand hangs from its end (y = +H) down; the bottom's sits on its end (y = -H)
        A.scale.y = -1; A.position.y = H * dir; B.position.y = -H * dir;
        A.scale.y = -dir; B.scale.y = dir;
        this._hb = hb + cone; this._ht = ht;
    }

    _resize() {
        const w = this.el.clientWidth || innerWidth, h = this.el.clientHeight || innerHeight;
        this.vw = w; this.vh = h;
        this.renderer.setSize(w, h, false);
        this.renderer.domElement.style.width = w + 'px'; this.renderer.domElement.style.height = h + 'px';
        this.camera.aspect = w / Math.max(1, h); this.camera.updateProjectionMatrix();
    }

    setRound(p, n) { this.p = clamp01(p); if (n !== this.n) { this.n = n; this._grains(); } }
    setInset(px) { this.inset = px; }
    flip() { this.flipT = this.time; this.flipFrom = this.up; this.shown = 0; }
    done() { this._doneT = this.time; }
    _grains() {
        this.grains.clear();
        const r = rng(5);
        for (let i = 0; i < Math.min(this.n, 24); i++) {
            const a = i * 2.4, d = 0.08 + Math.sqrt(i) * 0.08;
            const m = new THREE.Mesh(new THREE.IcosahedronGeometry(0.045 + r() * 0.01, 1), this.grainMat);
            m.position.set(Math.cos(a) * d, 0.07 + (i > 6 ? 0.03 : 0), Math.sin(a) * d); m.rotation.set(r() * 3, r() * 3, 0); m.castShadow = true;
            this.grains.add(m);
        }
    }

    start(active) {
        let n = 0, acc = 0;
        const loop = () => {
            this._raf = requestAnimationFrame(loop);
            if (active && !active()) return;
            const dt = Math.min(0.05, this.clock.getDelta());
            if (!this.vw) return;
            this.time += dt; this._frame(dt);
            n++; acc += dt * 1000;
            if (n === 90) { if (acc / n > 26 && this.dpr > 1) { this.dpr = Math.max(1, this.dpr * 0.75); this.renderer.setPixelRatio(this.dpr); this._resize(); } n = 0; acc = 0; }
        };
        loop();
    }

    _frame(dt) {
        const t = this.time;
        this.streamU.uTime.value = t;
        // turning the glass over
        const ft = (t - this.flipT) / 1.3;
        let rot = 0;
        if (ft >= 0 && ft < 1) {
            rot = ease(clamp01(ft)) * Math.PI;
            // lift, turn, set down
            this.holder.position.y = 1.32 + Math.sin(Math.PI * clamp01(ft)) * 0.35;
            this.holder.rotation.z = rot;
            this.streamU.uK.value = 0;
            return this._render();
        }
        if (ft >= 1 && this.holder.rotation.z !== 0) {
            // done turning: the sand is all at the top again, the glass's frame is upright
            this.holder.rotation.z = 0; this.holder.position.y = 1.32;
            this.shown = 0;
        }
        // the sand runs smoothly toward where the app says it is
        this.shown = lerp(this.shown, this.p, 1 - Math.exp(-dt * 2.5));
        const f = this.shown;
        this._sand(f, 1);
        const running = f > 0.001 && f < 0.999;
        this.streamU.uK.value = lerp(this.streamU.uK.value, running ? 1 : 0, 0.1);
        // the stream: from the neck down to the top of the pile
        const top = -0.02, bot = -H + this._hb;
        this.stream.scale.y = Math.max(0.001, top - bot); this.stream.position.y = (top + bot) / 2;
        this.stream.position.x = Math.sin(t * 13) * 0.002;
        this.puff.position.set(0, bot, 0);
        // a slow look around, like light moving over it
        const asp = this.vw / Math.max(1, this.vh), free = 1 - this.inset / Math.max(1, this.vh);
        const dist = Math.max(6.2, 6.2 / Math.min(1, asp * 1.6)) / Math.max(0.6, free) * 0.92;
        const a = 0.35 + Math.sin(t * 0.08) * 0.12;
        this.camera.position.set(Math.sin(a) * dist, 1.6 + dist * 0.25, Math.cos(a) * dist);
        this.camera.lookAt(0.2, 1.25, 0);
        this.camera.setViewOffset(this.vw, this.vh, 0, this.inset * 0.5, this.vw, this.vh);
        this.puffU.uPx.value = this.renderer.getPixelRatio() * this.vh / 60;
        this._render();
    }
    _render() { this.renderer.render(this.scene, this.camera); }
}
