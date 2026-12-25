// One voice call with Gemini Live, from the page: the mic goes up as 16 kHz PCM, her voice comes back as 24 kHz PCM.
// The token is one-use and locked by the Worker (model, voice, instructions), so this file only talks and listens.
//   const c = startCall({ token, model, wsBase, onLevel, onState, onText, onEnd }); c.mute(true); c.hangup();
// onState: 'connecting' | 'listening' | 'speaking'; onText(who, text) who 'me' | 'ai'; onEnd(reason, usedSeconds)

const WS = 'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContentConstrained';

const b64 = (bytes) => { let s = ''; for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000)); return btoa(s); };
const unb64 = (s) => { const bin = atob(s), out = new Uint8Array(bin.length); for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i); return out; };

// the mic, down to 16 kHz 16-bit, ~40 ms a chunk (runs in an AudioWorklet)
const WORKLET = `
class Down extends AudioWorkletProcessor {
  constructor() { super(); this.ratio = sampleRate / 16000; this.pos = 0; this.buf = new Int16Array(640); this.n = 0; }
  process(inputs) {
    const ch = inputs[0] && inputs[0][0];
    if (!ch) return true;
    while (this.pos < ch.length) {
      const v = Math.max(-1, Math.min(1, ch[Math.floor(this.pos)]));
      this.buf[this.n++] = v < 0 ? v * 0x8000 : v * 0x7fff;
      if (this.n === this.buf.length) { this.port.postMessage(this.buf.slice(0)); this.n = 0; }
      this.pos += this.ratio;
    }
    this.pos -= ch.length;
    return true;
  }
}
registerProcessor('down16k', Down);`;

export function startCall(o) {
    const t0 = Date.now();
    let ws = null, mic = null, inCtx = null, outCtx = null, node = null, an = null, ended = false, muted = false, ready = false;
    let playAt = 0;
    const live = new Set();
    let raf = 0, state = '';
    const setState = (s) => { if (s !== state) { state = s; o.onState && o.onState(s); } };

    function end(reason) {
        if (ended) return;
        ended = true;
        cancelAnimationFrame(raf);
        try { ws && ws.close(); } catch (e) {}
        try { mic && mic.getTracks().forEach((t) => t.stop()); } catch (e) {}
        try { inCtx && inCtx.close(); } catch (e) {}
        try { outCtx && outCtx.close(); } catch (e) {}
        o.onLevel && o.onLevel(0);
        o.onEnd && o.onEnd(reason, Math.round((Date.now() - t0) / 1000));
    }

    function stopVoice() {
        for (const s of live) { try { s.stop(); } catch (e) {} }
        live.clear();
        playAt = 0;
    }

    function play(pcm) {
        const n = pcm.length >> 1, f = new Float32Array(n), dv = new DataView(pcm.buffer, pcm.byteOffset, pcm.byteLength);
        for (let i = 0; i < n; i++) f[i] = dv.getInt16(i * 2, true) / 32768;
        const buf = outCtx.createBuffer(1, n, 24000);
        buf.copyToChannel(f, 0);
        const s = outCtx.createBufferSource();
        s.buffer = buf;
        s.connect(an);
        const at = Math.max(outCtx.currentTime + 0.03, playAt);
        s.start(at);
        playAt = at + buf.duration;
        live.add(s);
        s.onended = () => { live.delete(s); if (!live.size) setState('listening'); };
        setState('speaking');
    }

    // her voice level -> the mouth
    const lvl = new Uint8Array(512);
    function meter() {
        if (ended) return;
        if (an) {
            an.getByteTimeDomainData(lvl);
            let sum = 0;
            for (let i = 0; i < lvl.length; i++) { const v = (lvl[i] - 128) / 128; sum += v * v; }
            o.onLevel && o.onLevel(Math.min(1, Math.sqrt(sum / lvl.length) * 5));
        }
        raf = requestAnimationFrame(meter);
    }

    async function go() {
        setState('connecting');
        outCtx = new AudioContext({ sampleRate: 24000 });
        an = outCtx.createAnalyser();
        an.fftSize = 512;
        an.connect(outCtx.destination);
        await outCtx.resume().catch(() => {});
        mic = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true, channelCount: 1 } });
        if (ended) { mic.getTracks().forEach((t) => t.stop()); return; }
        inCtx = new AudioContext();
        await inCtx.audioWorklet.addModule(URL.createObjectURL(new Blob([WORKLET], { type: 'application/javascript' })));
        node = new AudioWorkletNode(inCtx, 'down16k');
        inCtx.createMediaStreamSource(mic).connect(node);
        node.port.onmessage = (e) => {
            if (!ready || muted || ended || !ws || ws.readyState !== 1) return;
            ws.send(JSON.stringify({ realtimeInput: { audio: { data: b64(new Uint8Array(e.data.buffer)), mimeType: 'audio/pcm;rate=16000' } } }));
        };
        const base = o.wsBase || WS;
        ws = new WebSocket(base + '?access_token=' + encodeURIComponent(o.token));
        ws.onopen = () => {
            ws.send(JSON.stringify({ setup: { model: 'models/' + String(o.model).replace(/^models\//, ''), generationConfig: { responseModalities: ['AUDIO'] }, inputAudioTranscription: {}, outputAudioTranscription: {} } }));
        };
        ws.onmessage = async (ev) => {
            let m;
            try { m = JSON.parse(typeof ev.data === 'string' ? ev.data : await ev.data.text()); } catch (e) { return; }
            if (m.setupComplete) {
                ready = true;
                setState('listening');
                meter();
                // she says hello first
                ws.send(JSON.stringify({ realtimeInput: { text: 'السلام عليكم' } }));
                return;
            }
            const sc = m.serverContent;
            if (sc) {
                if (sc.interrupted) { stopVoice(); setState('listening'); }
                const parts = (sc.modelTurn && sc.modelTurn.parts) || [];
                for (const p of parts) if (p.inlineData && p.inlineData.data) play(unb64(p.inlineData.data));
                if (sc.inputTranscription && sc.inputTranscription.text) o.onText && o.onText('me', sc.inputTranscription.text);
                if (sc.outputTranscription && sc.outputTranscription.text) o.onText && o.onText('ai', sc.outputTranscription.text);
            }
            if (m.goAway) end('time');
        };
        ws.onerror = () => end('net');
        ws.onclose = (ev) => end(ready ? 'closed' : 'refused:' + ev.code + ':' + String(ev.reason || '').slice(0, 80));
        if (o.sec) setTimeout(() => end('time'), o.sec * 1000);
    }
    go().catch((e) => end(e && e.name === 'NotAllowedError' ? 'mic' : 'start:' + String(e && e.message || e).slice(0, 60)));

    return {
        mute(v) { muted = !!v; if (mic) mic.getAudioTracks().forEach((t) => (t.enabled = !muted)); },
        hangup() { end('hangup'); },
        get ended() { return ended; },
    };
}
