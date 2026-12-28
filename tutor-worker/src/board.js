// اشرحلي على السبورة: the tutor plans a whiteboard explanation as steps, and the app draws them (lib/screens/board_page.dart).
// The model never places anything: it gives each step what to write and what to say, and the app lays the items out top
// to bottom. Everything is checked here before it reaches the app. A daily allowance per student (Iraq's day) is kept
// in the Worker's key-value store: 5 for everybody, 20 with Premium, both changeable from the panel (premCfg/board).

export const BOARD_SYSTEM = `أنت مدرس عراقي شاطر للسادس الإعدادي حسب المنهج العراقي، تشرح السؤال على سبورة بيضاء خطوة بخطوة مثل الأستاذ بالصف.
قسّم الشرح من 3 إلى 7 خطوات. كل خطوة بيها:
- say: الكلام اللي تحچيه بهاي الخطوة، جملة أو جملتين، باللهجة العراقية البغدادية الطبيعية مثل مدرّس خصوصي يحچي ويا طالب (هسه، شوف، يعني، خلي بالك، دير بالك، هيچ، شلون، ليش، عدنا، يطلعلك)، مو فصحى. ينقرا بصوت، فلا تكتب رموز ولا LaTeX؛ اكتب المعادلة بالكلام.
- items: من 1 إلى 4 أشياء تنكتب على السبورة بهاي الخطوة، بالترتيب.
أنواع items (k):
- title: عنوان قصير (أول خطوة بس).
- text: سطر كتابة قصير. c لونه: blue للشرح، red للمهم، green للجواب، ink للعادي.
- eq: معادلة أو قانون أو تعويض بالرموز العادية، مثل: a = F / m = 20 / 4 = 5 m/s² (بدون LaTeX).
- box: الجواب النهائي داخل مربع.
- tip: ملاحظة مهمة للوزاري.
- flow: سلسلة من 2 إلى 4 مربعات صغيرة بيناتها أسهم (مثل تفاعل أو خطوات)، parts النصوص بالترتيب، كل وحدة أقل من 20 حرف.
- table: جدول صغير، rows صفوف، كل صف خلايا نصية، حد أعلى 5 صفوف و4 أعمدة، والصف الأول العناوين.
- grid: صيغة تركيبية مرسومة (للكيمياء خصوصاً). grid أسطر نصية، كل حرف بخانة وحدة: الذرات حروف (C H O N...)، و- آصرة أفقية، و= آصرة مزدوجة أفقية، و| آصرة عمودية، و‖ آصرة مزدوجة عمودية، والمسافة فراغ. خلي كل ذرة فوق أو تحت الآصرة اللي تربطها بنفس الخانة. مثال حمض الخليك (5 أسطر):
"    O"
"    ‖"
"H-C-C-O-H"
"  |"
"  H"
خلي الذرة بخانة وحدة (Cl تنكتب Cl بخانة وحدة مسموح).
ممكن تحط circle: true على أي item حتى ينرسم حوله دائرة حمرا، وarrow: true حتى ينرسم سهم من اللي قبله إله.
اكتب كلام السبورة قصير (أقل من 60 حرف للسطر). لا تطلع عن السؤال، وإذا السؤال مو دراسي ارجع خطوة وحدة تكول بيها إنك تشرح الدروس بس.`;

const ITEM = {
    type: 'object',
    properties: {
        k: { type: 'string', enum: ['title', 'text', 'eq', 'box', 'tip', 'table', 'grid', 'flow'] },
        t: { type: 'string' },
        c: { type: 'string', enum: ['blue', 'red', 'green', 'ink'] },
        rows: { type: 'array', items: { type: 'array', items: { type: 'string' } } },
        grid: { type: 'array', items: { type: 'string' } },
        parts: { type: 'array', items: { type: 'string' } },
        circle: { type: 'boolean' },
        arrow: { type: 'boolean' },
    },
    required: ['k'],
};
export const BOARD_JSON_SCHEMA = {
    type: 'object',
    properties: {
        title: { type: 'string' },
        steps: { type: 'array', items: { type: 'object', properties: { say: { type: 'string' }, items: { type: 'array', items: ITEM } }, required: ['say', 'items'] } },
    },
    required: ['title', 'steps'],
};

const KINDS = ['title', 'text', 'eq', 'box', 'tip', 'table', 'grid', 'flow'];
const COLORS = ['blue', 'red', 'green', 'ink'];
const s = (v, n) => (typeof v === 'string' ? v.replace(/[\u0000-\u0008\u000b-\u001f]/g, '').trim().slice(0, n) : '');
// a grid line keeps its spaces (they place the atoms), only the right end is trimmed
const g = (v) => (typeof v === 'string' ? v.replace(/[\u0000-\u001f]/g, '').replace(/\s+$/, '').slice(0, 24) : '');

function cleanItem(x) {
    if (!x || typeof x !== 'object' || !KINDS.includes(x.k)) return null;
    const o = { k: x.k };
    if (x.k === 'table') {
        const rows = (Array.isArray(x.rows) ? x.rows : []).filter(Array.isArray).slice(0, 5).map((r) => r.slice(0, 4).map((c) => s(String(c ?? ''), 40)));
        const w = Math.max(0, ...rows.map((r) => r.length));
        if (!rows.length || w < 1) return null;
        o.rows = rows.map((r) => [...r, ...Array(w - r.length).fill('')]);
    } else if (x.k === 'grid') {
        const lines = (Array.isArray(x.grid) ? x.grid : []).slice(0, 9).map(g);
        while (lines.length && !lines[lines.length - 1]) lines.pop();
        while (lines.length && !lines[0]) lines.shift();
        if (!lines.length || !/[A-Za-z]/.test(lines.join(''))) return null;
        o.grid = lines;
    } else if (x.k === 'flow') {
        const parts = (Array.isArray(x.parts) ? x.parts : []).map((v) => s(v, 24)).filter(Boolean).slice(0, 4);
        if (parts.length < 2) return null;
        o.parts = parts;
    } else {
        o.t = s(x.t, x.k === 'title' ? 80 : 120);
        if (!o.t) return null;
    }
    if (COLORS.includes(x.c)) o.c = x.c;
    if (x.circle === true) o.circle = true;
    if (x.arrow === true) o.arrow = true;
    return o;
}

export function cleanBoard(b) {
    const steps = (b && Array.isArray(b.steps) ? b.steps : []).slice(0, 8).map((st) => {
        const items = (st && Array.isArray(st.items) ? st.items : []).map(cleanItem).filter(Boolean).slice(0, 4);
        return { say: s(st && st.say, 320), items };
    }).filter((st) => st.items.length || st.say);
    // a title only at the top
    steps.forEach((st, i) => { if (i > 0) st.items.forEach((it) => { if (it.k === 'title') it.k = 'text'; }); });
    if (!steps.length || !steps.some((st) => st.items.length)) return null;
    return { title: s(b && b.title, 80) || 'شرح على السبورة', steps };
}

// ---------- the daily allowance ----------
export const boardDay = (now) => { const d = new Date(now + 3 * 3600000); return d.getUTCFullYear() * 10000 + (d.getUTCMonth() + 1) * 100 + d.getUTCDate(); };
export function boardLimit(cfg, prem) {
    const b = cfg && typeof cfg.board === 'object' && cfg.board ? cfg.board : {};
    const v = prem ? b.prem : b.free, def = prem ? 20 : 5;
    const n = Number(v);
    return v != null && Number.isFinite(n) && n >= 0 ? Math.min(200, Math.round(n)) : def;
}
// -> { ok, left, undo() }
export async function takeBoard(kv, uid, limit, now) {
    if (!kv) return { ok: limit > 0, left: limit, undo: async () => {} };
    const key = 'bd:' + uid + ':' + boardDay(now);
    const used = Number(await kv.get(key)) || 0;
    if (used >= limit) return { ok: false, left: 0, undo: async () => {} };
    await kv.put(key, String(used + 1), { expirationTtl: 2 * 86400 });
    return {
        ok: true, left: limit - used - 1,
        undo: async () => { try { const n = Number(await kv.get(key)) || 0; await kv.put(key, String(Math.max(0, n - 1)), { expirationTtl: 2 * 86400 }); } catch { /* stays counted */ } },
    };
}
export async function boardLeft(kv, uid, limit, now) {
    if (!kv) return limit;
    return Math.max(0, limit - (Number(await kv.get('bd:' + uid + ':' + boardDay(now))) || 0));
}

export function boardPrompt(q, subject) {
    return (subject ? 'المادة: ' + subject + '\n' : '') + 'اشرحلي هذا السؤال على السبورة:\n' + (q || '(السؤال بالصورة)');
}
