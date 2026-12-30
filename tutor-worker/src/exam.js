// Small pure helpers for the exams feature and the new-video pushes (tested in tools/exam-test.mjs).

// An exam from the model is cut down to what the app can show: at most 12 questions with 10 parts each, whole-number marks.
export function cleanExam(e, o) {
    const secs = (e && Array.isArray(e.sections) ? e.sections : []).filter((x) => x && typeof x === 'object').slice(0, 12).map((x, i) => ({
        n: String(x.n || 'س' + (i + 1)).slice(0, 12), head: String(x.head || '').slice(0, 200), marks: Math.max(0, Math.min(100, Math.round(Number(x.marks) || 0))),
        parts: (Array.isArray(x.parts) ? x.parts : []).filter((p) => p && typeof p === 'object').slice(0, 10).map((p) => ({ l: String(p.l || '').slice(0, 6), q: String(p.q || '').slice(0, 900), m: Math.max(0, Math.min(100, Math.round(Number(p.m) || 0))) })).filter((p) => p.q),
    })).filter((x) => x.parts.length);
    return secs.length ? { title: String(e.title || o.chapter || 'امتحان').slice(0, 100), sections: secs } : null;
}

// a fixed UUID made from a text (OneSignal wants its idempotency key in UUID form)
export async function uuidOf(text) {
    const h = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text))).slice(0, 16);
    h[6] = (h[6] & 0x0f) | 0x50; h[8] = (h[8] & 0x3f) | 0x80;
    const x = Array.from(h, (b) => b.toString(16).padStart(2, '0')).join('');
    return x.slice(0, 8) + '-' + x.slice(8, 12) + '-' + x.slice(12, 16) + '-' + x.slice(16, 20) + '-' + x.slice(20);
}

// ---------- بنك الأسئلة: multiple-choice questions out of a handout's pages (panel only; the admin approves each one) ----------
export const BANK_SYSTEM = `أنت مدرّس عراقي تجهّز بنك أسئلة اختيار من متعدد لطلاب السادس الإعدادي من صور صفحات تُعطى لك.
- اعتمد فقط على المكتوب بالصفحات. لا تخترع معلومة غير موجودة بيها.
- إذا الصفحة بيها أسئلة اختيار من متعدد جاهزة، انقلها كما هي مع جوابها الصحيح. إذا الجواب الصحيح غير مؤشر وما تكدر تحدده من الصفحة أو من قاعدة ثابتة بالمادة، اترك السؤال.
- الأسئلة المقالية القصيرة والتعاريف والقوانين والحقائق: حوّلها لسؤال اختيار إذا كان إلها جواب واحد واضح لا خلاف عليه.
- لكل سؤال جواب صحيح واحد و3 أجوبة غلط من نفس النوع والطول تقريباً، معقولة بس غلط أكيد. ممنوع "كل ما سبق" و"لا شيء مما سبق".
- السؤال مفهوم لحاله بدون الرجوع للصفحة: لا تكتب "حسب الشكل" أو "في الفقرة السابقة". أقصر من 200 حرف، وكل جواب أقصر من 80 حرف.
- نفس لغة الصفحات (العربية الفصحى، أو الإنكليزية لمادة الإنكليزي). الرموز والمعادلات بكتابة عادية بدون LaTeX.
- 12 سؤال بالكثير. إذا الصفحات ما بيها مادة دراسية (غلاف، فهرس، إعلان) ارجع قائمة فاضية.`;

const flat = (t) => String(t == null ? '' : t).replace(/\s+/g, ' ').trim();
const same = (t) => t.replace(/[\u064B-\u065F\u0640]/g, '').replace(/[أإآ]/g, 'ا').replace(/ة/g, 'ه').replace(/ى/g, 'ي').replace(/[؟?.،,:\s]+/g, ' ').trim().toLowerCase();
// what the model wrote -> [{ q, o: [right, wrong, wrong, wrong] }]: whole questions only, no two answers alike, no question twice
export function cleanBank(x) {
    const out = [], seen = new Set();
    for (const it of (x && Array.isArray(x.questions) ? x.questions : [])) {
        if (!it || typeof it !== 'object') continue;
        const q = flat(it.q), o = [flat(it.right)], had = new Set([same(o[0])]);
        for (const w of (Array.isArray(it.wrong) ? it.wrong : [])) { const t = flat(w); if (t && t.length <= 120 && !had.has(same(t)) && o.length < 4) { had.add(same(t)); o.push(t); } }
        if (q.length < 5 || q.length > 300 || !o[0] || o[0].length > 120 || o.length !== 4 || seen.has(same(q))) continue;
        seen.add(same(q)); out.push({ q, o });
        if (out.length >= 12) break;
    }
    return out;
}
