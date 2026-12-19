// الفيزياء التفاعلية 3D: the 6th scientific physics book, chapter by chapter. Each chapter has simulations the student
// moves by hand (three.js or canvas), every law with a small calculator, the book's activities step by step (each opens
// its simulation) and a quiz. This file is the page; every chapter is its own module in js/phys/chN.js (loaded with
// import() only when opened, like js/bio). A chapter module's default export: { laws, acts, quiz, sims }, where
// sims = [{ id, t, d, mount(box, kit) -> stop() }]. Loaded on demand by app._need('phys').
(function () {
    // older phones' canvas lacks roundRect (used by the drawings): a plain version
    if (window.CanvasRenderingContext2D && !CanvasRenderingContext2D.prototype.roundRect) {
        CanvasRenderingContext2D.prototype.roundRect = function (x, y, w, h, r) {
            const a = [].concat(r == null ? 0 : r), tl = +a[0] || 0, tr = +(a[1] ?? a[0]) || 0, br = +(a[2] ?? a[0]) || 0, bl = +(a[3] ?? a[1] ?? a[0]) || 0;
            this.moveTo(x + tl, y); this.lineTo(x + w - tr, y); this.arcTo(x + w, y, x + w, y + tr, tr); this.lineTo(x + w, y + h - br); this.arcTo(x + w, y + h, x + w - br, y + h, br);
            this.lineTo(x + bl, y + h); this.arcTo(x, y + h, x, y + h - bl, bl); this.lineTo(x, y + tl); this.arcTo(x, y, x + tl, y, tl); return this;
        };
    }
    const esc = (s) => escapeHtml(String(s == null ? '' : s));
    const CH = [
        { n: 1, f: 'ch1', t: 'المتسعات', d: 'السعة، الربط، العوازل والطاقة', c: '#0EA5E9' },
        { n: 2, f: 'ch2', t: 'الحث الكهرومغناطيسي', d: 'فاراداي، لنز، المولدة والمحولة', c: '#8B5CF6' },
        { n: 3, f: 'ch3', t: 'التيار المتناوب', d: 'الرادة، المعاوقة، الرنين والقدرة', c: '#F59E0B' },
        { n: 4, f: 'ch4', t: 'الموجات الكهرومغناطيسية', d: 'توليدها، الهوائي والطيف', c: '#EC4899' },
        { n: 5, f: 'ch5', t: 'البصريات الفيزيائية', d: 'التداخل، الحيود والاستقطاب', c: '#10B981' },
        { n: 6, f: 'ch6', t: 'الفيزياء الحديثة', d: 'الكهروضوئية، كومبتن ودي برولي', c: '#6366F1' },
        { n: 7, f: 'ch7', t: 'إلكترونيات الحالة الصلبة', d: 'شبه الموصلات، الثنائي والترانزستر', c: '#EF4444' },
        { n: 8, f: 'ch8', t: 'الفيزياء النووية', d: 'النواة، الاضمحلال والانشطار', c: '#14B8A6' },
    ];
    const TABS = [['sim', 'المحاكاة'], ['laws', 'القوانين'], ['act', 'النشاطات'], ['quiz', 'اختبر نفسك']];
    // what the student has done, per chapter (on the phone): sims opened, quiz answers right
    const KEY = 'isp:phys:v1';
    const prog = () => { try { return JSON.parse(localStorage.getItem(KEY) || '{}') || {}; } catch (e) { return {}; } };
    const mark = (f, k, id) => { try { const p = prog(); p[f] = p[f] || {}; p[f][k] = p[f][k] || {}; p[f][k][id] = 1; localStorage.setItem(KEY, JSON.stringify(p)); } catch (e) {} };

    Object.assign(app, {
        PHYS_CHAPTERS: CH,
        _physImport(f) {
            this._physMods = this._physMods || {};
            if (!this._physMods[f]) this._physMods[f] = import(new URL('js/phys/' + f + '.js?v=' + (window.APP_VER || '1'), document.baseURI).href).then((m) => m.default).catch((e) => { delete this._physMods[f]; throw e; });
            return this._physMods[f];
        },
        physOpen() { this._physScr = { s: 'list' }; this._physRender(); },
        physBack() {
            const s = this._physScr;
            if (s && s.s === 'ch') { this._physStop(); this._physScr = { s: 'list' }; this._physRender(); return; }
            this.goBack();
        },
        _physStop() { if (this._physStopFn) { try { this._physStopFn(); } catch (e) {} this._physStopFn = null; } },
        _physClose() { this._physStop(); this._physScr = null; },
        _physPct(c, mod) {
            const p = (prog()[c.f] || {}), sims = Object.keys(p.sim || {}).length, q = Object.keys(p.quiz || {}).length;
            if (!mod) return Math.min(100, (sims + q) * 8);
            const tot = (mod.sims || []).length + (mod.quiz || []).length;
            return tot ? Math.round((sims + q) / tot * 100) : 0;
        },
        async _physRender() {
            const box = document.getElementById('physContent'), s = this._physScr;
            if (!box || !s) return;
            const t = document.getElementById('physTitle'), sub = document.getElementById('physSub');
            if (s.s === 'list') {
                if (t) t.textContent = 'الفيزياء التفاعلية 3D'; if (sub) sub.textContent = 'السادس العلمي';
                box.innerHTML = `<div class="ph">
                    <div class="ph-hero"><b>المختبر بجيبك</b><p>كل فصل بيه محاكاة تحركها بإيدك، كل القوانين ويا حاسبة، ونشاطات الكتاب خطوة بخطوة.</p>
                        <div class="ph-hrow"><div><small>الفصول</small><strong>8</strong></div><div><small>لكل فصل</small><strong>3D</strong></div><div><small>القوانين</small><strong>كلها</strong></div></div></div>
                    ${CH.map((c, i) => `<button class="ph-ch" ${c.f ? `onclick="app.physCh(${i})"` : 'disabled'}>
                        <span class="ph-n" style="background:${c.c}">${c.n}</span>
                        <span class="ph-ct"><b>${esc(c.t)}</b><small>${esc(c.d)}</small>${c.f ? `<span class="ph-bar"><i style="width:${this._physPct(c)}%"></i></span>` : ''}</span>
                        ${c.f ? '<i data-lucide="chevron-left" class="ph-go"></i>' : '<span class="ph-soon">قريباً</span>'}</button>`).join('')}
                </div>`;
                lucide.createIcons();
                return;
            }
            const c = CH[s.i];
            if (t) t.textContent = 'الفصل ' + c.n + ': ' + c.t; if (sub) sub.textContent = c.d;
            if (!s.mod) {
                box.innerHTML = '<div class="ph"><div class="sh-load"><i></i><i></i><i></i></div></div>';
                try { s.mod = await this._physImport(c.f); } catch (e) { box.innerHTML = '<div class="ph"><p class="ph-err">ما انفتح الفصل. تأكد من النت وارجع جرب.</p></div>'; return; }
                if (this._physScr !== s) return;
            }
            const m = s.mod, tab = s.tab || 'sim';
            const head = `<div class="ph-tabs">${TABS.map(([k, n]) => `<button class="${k === tab ? 'on' : ''}" onclick="app.physTab('${k}')">${n}</button>`).join('')}</div>`;
            this._physStop();
            if (tab === 'sim') {
                const sim = m.sims.find((x) => x.id === s.sim) || m.sims[0];
                s.sim = sim.id;
                box.innerHTML = `<div class="ph">${head}
                    <div class="ph-chips">${m.sims.map((x) => `<button class="${x.id === sim.id ? 'on' : ''}" onclick="app.physSim('${x.id}')">${esc(x.t)}</button>`).join('')}</div>
                    <p class="ph-sd">${esc(sim.d || '')}</p><div id="physSim"></div></div>`;
                lucide.createIcons();
                mark(c.f, 'sim', sim.id);
                const el = document.getElementById('physSim');
                try { this._physStopFn = await sim.mount(el, this._physKit()); } catch (e) { console.warn('phys sim', e); el.innerHTML = '<p class="ph-err">ما اشتغلت المحاكاة على هذا الجهاز.</p>'; }
                return;
            }
            if (tab === 'laws') {
                box.innerHTML = `<div class="ph">${head}${m.laws.map((g) => `<h3 class="ph-h">${esc(g.g)}</h3>${g.l.map((L, i) => this._physLaw(L, g.g + i)).join('')}`).join('')}</div>`;
                this._physCalcs(m);
            } else if (tab === 'act') {
                box.innerHTML = `<div class="ph">${head}${m.acts.map((a) => `<div class="ph-act"><h4>${esc(a.t)}</h4>${a.tools ? `<p class="ph-tools"><b>الأدوات:</b> ${esc(a.tools)}</p>` : ''}
                    <ol>${a.steps.map((x) => `<li>${esc(x)}</li>`).join('')}</ol><div class="ph-res"><b>نستنتج:</b> ${esc(a.res)}</div>
                    ${a.sim ? `<button class="ph-try" onclick="app.physSim('${a.sim}')"><i data-lucide="play"></i>جربه بالمحاكاة</button>` : ''}</div>`).join('')}</div>`;
            } else {
                const done = (prog()[c.f] || {}).quiz || {};
                box.innerHTML = `<div class="ph">${head}<p class="ph-sd">${Object.keys(done).length} من ${m.quiz.length} جاوبتها صح</p>${m.quiz.map((q, k) => `<div class="ph-q" id="phq${k}"><p>${k + 1}. ${esc(q.q)}</p>
                    ${q.o.map((o, j) => `<button onclick="app.physAns(${k},${j})">${esc(o)}</button>`).join('')}<div class="ph-why">${esc(q.w)}</div></div>`).join('')}</div>`;
            }
            lucide.createIcons();
        },
        physCh(i) { this._physStop(); this._physScr = { s: 'ch', i, tab: 'sim' }; this._physRender(); window.scrollTo({ top: 0 }); },
        physTab(k) { const s = this._physScr; if (!s || s.s !== 'ch') return; s.tab = k; this._physRender(); window.scrollTo({ top: 0 }); },
        physSim(id) { const s = this._physScr; if (!s || s.s !== 'ch') return; s.tab = 'sim'; s.sim = id; this._physRender(); window.scrollTo({ top: 0 }); },
        physAns(k, j) {
            const s = this._physScr, q = s && s.mod && s.mod.quiz[k], el = document.getElementById('phq' + k);
            if (!q || !el || el.classList.contains('ans')) return;
            el.classList.add('ans');
            el.querySelectorAll('button').forEach((b, x) => { if (x === q.a) b.classList.add('ok'); else if (x === j) b.classList.add('no'); });
            if (j === q.a) mark(CH[s.i].f, 'quiz', k);
            try { navigator.vibrate && navigator.vibrate(j === q.a ? 12 : [20, 40, 20]); } catch (e) {}
        },
        _physLaw(L, key) {
            return `<div class="ph-law" data-k="${esc(key)}"><h4>${esc(L.t)}${L.star ? '<span class="ph-star">مهم للوزاري</span>' : ''}</h4>
                <div class="ph-f" dir="ltr">${L.f}</div>${L.s ? `<div class="ph-sym">${L.s}</div>` : ''}${L.n ? `<div class="ph-note">${esc(L.n)}</div>` : ''}
                ${L.c ? `<div class="ph-calc">${L.c.map(([n, u, v], j) => `<label><span>${n}</span><input type="number" inputmode="decimal" step="any" value="${v}" data-j="${j}">${u ? `<em>${u}</em>` : ''}</label>`).join('')}<b class="ph-r" dir="ltr"></b></div>` : ''}</div>`;
        },
        _physCalcs(m) {
            const all = {};
            m.laws.forEach((g) => g.l.forEach((L, i) => { all[g.g + i] = L; }));
            document.querySelectorAll('#physContent .ph-law').forEach((el) => {
                const L = all[el.dataset.k]; if (!L || !L.c) return;
                const ins = el.querySelectorAll('input'), r = el.querySelector('.ph-r');
                const run = () => { const v = [...ins].map((x) => parseFloat(x.value)); let out = '—'; try { if (v.every((x) => isFinite(x))) out = L.fn(...v); } catch (e) {} r.textContent = '= ' + out; };
                ins.forEach((x) => { x.oninput = run; });
                run();
            });
        },
        // what the simulations share: number formatting with prefixes, a toast line inside the stage, and the page's theme
        _physKit() {
            const P = [[1e-15, 'f'], [1e-12, 'p'], [1e-9, 'n'], [1e-6, 'µ'], [1e-3, 'm'], [1, ''], [1e3, 'k'], [1e6, 'M'], [1e9, 'G'], [1e12, 'T'], [1e15, 'P'], [1e18, 'E'], [1e21, 'Z']];
            return {
                si(x, u, dig = 2) { const a = Math.abs(x); if (!isFinite(x)) return '—'; if (a === 0) return '0 ' + u; let p = P[0]; for (const q of P) if (a >= q[0] * 0.9995) p = q; const v = x / p[0]; return (Math.abs(v) >= 100 ? v.toFixed(0) : v.toFixed(dig)) + ' ' + p[1] + u; },
                dark: () => document.documentElement.classList.contains('dark'),
                vib(ms) { try { navigator.vibrate && navigator.vibrate(ms || 8); } catch (e) {} },
                tip(stage, text) {
                    let el = stage.querySelector('.ph-tip');
                    if (!el) { el = document.createElement('div'); el.className = 'ph-tip'; stage.appendChild(el); }
                    el.textContent = text; el.classList.add('on'); clearTimeout(el._t); el._t = setTimeout(() => el.classList.remove('on'), 3400);
                },
            };
        },
    });
})();
