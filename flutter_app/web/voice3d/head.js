// The 3D teacher of المكالمة الصوتية (teacher.glb, made with MPFB from MakeHuman assets; see voice3d/CREDITS.md).
// Head and shoulders in view; she blinks, looks about, smiles a little, and moves her mouth with setTalk(0..1).
import * as THREE from '../js/vendor/three.module.min.js';
import { GLTFLoader } from '../js/vendor/GLTFLoader.js';
import { RoomEnvironment } from '../js/vendor/RoomEnvironment.js';
import { MeshoptDecoder } from '../js/vendor/meshopt_decoder.module.js';

export async function makeHead(canvas, url) {
    const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
    renderer.setPixelRatio(Math.min(2, window.devicePixelRatio || 1));
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    const scene = new THREE.Scene();
    const pm = new THREE.PMREMGenerator(renderer);
    scene.environment = pm.fromScene(new RoomEnvironment(), 0.04).texture;
    scene.environmentIntensity = 0.6;
    scene.add(new THREE.HemisphereLight(0xfff4ea, 0x324a3c, 0.6));
    const key = new THREE.DirectionalLight(0xfff0e0, 2.0); key.position.set(2, 3, 4); scene.add(key);
    const rim = new THREE.DirectionalLight(0xcdf3dd, 1.4); rim.position.set(-3, 2, -3); scene.add(rim);

    const gltf = await new GLTFLoader().setMeshoptDecoder(MeshoptDecoder).loadAsync(url);
    const model = gltf.scene;
    scene.add(model);
    const faces = [], bones = {};
    model.traverse((o) => {
        if (o.isMesh) { o.frustumCulled = false; if (o.morphTargetDictionary) faces.push(o); }
        if (o.isBone) bones[o.name.replace(/_/g, ' ').toLowerCase()] = o;
    });
    // arms down from the A pose (MPFB's game engine rig)
    if (bones['upperarm l']) bones['upperarm l'].rotateY(0.7);
    if (bones['upperarm r']) bones['upperarm r'].rotateY(-0.7);
    model.updateMatrixWorld(true);
    const head = bones['head'], neck = bones['neck 01'];
    const box = new THREE.Box3().setFromObject(model);
    const h = box.max.y - box.min.y;
    const look = new THREE.Vector3();
    if (head) head.getWorldPosition(look); else look.set(0, box.max.y - h * 0.1, 0);
    look.y -= h * 0.005;
    const cam = new THREE.PerspectiveCamera(22, 1, 0.01, 100);
    cam.position.copy(look).add(new THREE.Vector3(0, h * 0.02, h * 1.1));
    cam.lookAt(look);

    const set = (k, v) => {
        for (const m of faces) { const i = m.morphTargetDictionary[k]; if (i !== undefined) m.morphTargetInfluences[i] = v; }
    };
    const vis = ['viseme_aa', 'viseme_E', 'viseme_I', 'viseme_O', 'viseme_U'];
    const h0 = head ? head.quaternion.clone() : null;
    const e = new THREE.Euler(), q = new THREE.Quaternion();
    let talk = 0, want = 0, vi = 0, viT = 0, blinkAt = 1.5, listen = 0, alive = true;
    function size() {
        const w = canvas.clientWidth || 1, hh = canvas.clientHeight || 1;
        renderer.setSize(w, hh, false); cam.aspect = w / hh; cam.updateProjectionMatrix();
    }
    size();
    addEventListener('resize', size);
    const t0 = performance.now();
    function frame(now) {
        if (!alive) return;
        const t = (now - t0) / 1000;
        talk += (want - talk) * (want > talk ? 0.6 : 0.35);
        if (t > viT) { vi = (vi + 1 + Math.floor(Math.random() * 3)) % vis.length; viT = t + 0.08 + Math.random() * 0.08; }
        for (const v of vis) set(v, 0);
        set(vis[vi], talk * 0.65);
        set('jawOpen', talk * 0.22);
        const smile = 0.16 + 0.08 * Math.sin(t * 0.3);
        set('mouthSmileLeft', smile); set('mouthSmileRight', smile);
        set('browInnerUp', talk * 0.25 * (0.5 + 0.5 * Math.sin(t * 2.1)) + listen * 0.15);
        const b = t > blinkAt ? Math.max(0, 1 - Math.abs(t - blinkAt - 0.07) / 0.07) : 0;
        if (t > blinkAt + 0.15) blinkAt = t + 2 + Math.random() * 3;
        set('eyeBlinkLeft', b); set('eyeBlinkRight', b);
        if (head) {
            const yaw = Math.sin(t * 0.43) * 0.1, nod = Math.sin(t * 0.6) * 0.03 + talk * 0.035 * Math.sin(t * 5) + listen * 0.04;
            e.set(nod, yaw, Math.sin(t * 0.31) * 0.025 + listen * 0.05, 'YXZ');
            head.quaternion.copy(h0).multiply(q.setFromEuler(e));
        }
        renderer.render(scene, cam);
        requestAnimationFrame(frame);
    }
    requestAnimationFrame(frame);
    return {
        setTalk: (v) => { want = Math.max(0, Math.min(1, v)); },
        setListen: (v) => { listen = v ? 1 : 0; },
        stop: () => { alive = false; renderer.dispose(); },
    };
}
