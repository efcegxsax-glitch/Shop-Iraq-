// Getting a 3D page ready before it shows (forest3d, garden3d): every picture loaded (three's default loading
// manager sees all of them), the shaders compiled and a few frames drawn hidden, so the page never shows a black
// land or a bare tree first, and the first seconds are smooth (no stutter while the camera flies in).
// Import it before the scene, so the loads the scene starts are counted.
import * as THREE from 'three';

const LM = THREE.DefaultLoadingManager;
let busy = false;
const waiters = [];
LM.onStart = () => { busy = true; };
LM.onLoad = () => { busy = false; waiters.splice(0).forEach((f) => f()); };

const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const frame = () => new Promise((r) => requestAnimationFrame(r));

export async function warm({ renderer, scene, camera, draw, frames = 3, max = 20000 }) {
    await frame();   // the loads started by the scene's constructor are known by now
    // some loads start others when they end (the grass, then its flowers): wait until it stays quiet
    const until = performance.now() + max;
    while (performance.now() < until) {
        if (busy) await Promise.race([new Promise((r) => waiters.push(r)), wait(until - performance.now())]);
        await wait(120);
        if (!busy) break;
    }
    try {
        if (renderer.compileAsync) await Promise.race([renderer.compileAsync(scene, camera), wait(8000)]);
        else renderer.compile(scene, camera);
    } catch (e) { /* drawn anyway */ }
    for (let i = 0; i < frames; i++) { try { draw(); } catch (e) {} await frame(); }
}
