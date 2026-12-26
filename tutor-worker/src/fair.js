// How suspicious one student's study looks, 0 to 100. The same text is in admin.html (tools/fair-test.mjs compares them): change both.
/* fair:start */
const FAIR_KINDS = { room: 'غرفتي', glow: 'ضوّي العراق', shan: 'شناشيل', window: 'شباك العاصفة', baghdad: 'مطر بغداد', harvest: 'ساعة الحصاد', compass: 'بوصلة الدراسة', flight: 'الرحلة الجوية', train: 'قطار الدراسة', timer: 'المؤقت', focus: 'وضع التركيز', garden: 'شجرتي', forest: 'غابة العراق', govwar: 'حرب المحافظات', gather: 'تجمع دراسي', rooms: 'غرفتنا' };
// Baghdad's day and hour, wherever this runs
const fairDay = (t) => new Date(t + 10800000).toISOString().slice(0, 10);
const fairTime = (t) => { const d = new Date(t + 10800000), h = d.getUTCHours(); return (h % 12 || 12) + ':' + String(d.getUTCMinutes()).padStart(2, '0') + (h < 12 ? ' ص' : ' م'); };
const fairHm = (m) => [m >= 60 ? Math.floor(m / 60) + ' ساعة' : '', m % 60 ? (m % 60) + ' دقيقة' : ''].filter(Boolean).join(' و') || '0';
// log: studyLog rows; tamper: this student's rows; devs: { phone: last time }; since: rows before it were looked at already
function fairScore({ log, tamper, devs, since, now }) {
    const why = [], add = (p, t) => { if (p > 0) why.push({ p, t }); }, name = (k) => FAIR_KINDS[k] || k;
    const L = Object.values(log || {}).filter((r) => r && r.e > since && r.e > r.s && r.m > 0).sort((a, b) => a.s - b.s);
    // Two lines that count more minutes together than the time from the first's start to the last's end can only have run at once.
    // (Lines that merely overlap may be one timer paused while the other ran.)
    const two = []; let extra = 0;
    for (let i = 0; i < L.length; i++) for (let j = i + 1; j < L.length && L[j].s < L[i].e; j++) {
        const a = L[i], b = L[j], x = Math.floor(a.m + b.m - (Math.max(a.e, b.e) - a.s) / 60000);
        if (x < 5) continue;
        extra += x; two.push({ a, b, x });
    }
    if (two.length) {
        const w = two.sort((p, q) => q.x - p.x)[0];
        add(Math.min(55, 20 + Math.round(extra / 5)), `مؤقتين بنفس الوقت ${two.length > 1 ? two.length + ' مرات' : 'مرة'}، ${fairHm(extra)} زايدة (أكبرها ${fairDay(w.b.s)} ${fairTime(w.b.s)}: ${name(w.a.k)} + ${name(w.b.k)})`);
    }
    const days = {};
    L.forEach((r) => { const d = fairDay(r.e); days[d] = (days[d] || 0) + r.m; });
    const long = Object.keys(days).filter((d) => days[d] > 840).sort((a, b) => days[b] - days[a]);
    if (long.length) add(Math.min(50, (days[long[0]] > 1080 ? 40 : 25) + 10 * (long.length - 1)), long.length > 1 ? `${long.length} أيام فوق 14 ساعة (أكثرها ${long[0]}: ${fairHm(days[long[0]])})` : `يوم ${long[0]}: ${fairHm(days[long[0]])} دراسة`);
    const T = Object.values(tamper || {}).filter((r) => r && r.at > since), n = (k) => T.filter((r) => r.k === k).length, times = (c) => (c > 1 ? ' ' + c + ' مرات' : '');
    if (n('clock_change')) add(Math.min(60, 30 * n('clock_change')), 'قدّم ساعة موبايله والمؤقت شغّال' + times(n('clock_change')));
    if (n('two_timers')) add(Math.min(20, 10 * n('two_timers')), 'شغّل أكثر من مؤقت سوة' + times(n('two_timers')));
    if (n('fake_premium')) add(40, 'غيّر علامة Premium بالجهاز بدون اشتراك');
    if (n('denied_write')) add(Math.min(30, 10 * n('denied_write')), 'حاول يكتب بمكان محمي' + times(n('denied_write')));
    const D = Object.values(devs || {}).filter((t) => t > now - 7 * 86400000).length;
    if (D >= 3) add(D >= 5 ? 35 : 15, `الحساب انفتح من ${D} أجهزة بآخر أسبوع`);
    why.sort((a, b) => b.p - a.p);
    return { s: Math.min(100, why.reduce((x, r) => x + r.p, 0)), why: why.map((r) => r.t) };
}
// When the weeks (from Saturday) and months around `now` begin, for the ranking's daily limit: lbCap/{key}
function fairCaps(now) {
    const o = {}, day = 86400000, b = new Date(now + 10800000), mid = Math.floor((now + 10800000) / day) * day, sat = mid - ((b.getUTCDay() + 1) % 7) * day;
    for (let i = -1; i <= 8; i++) o[new Date(sat + i * 7 * day).toISOString().slice(0, 10)] = sat + i * 7 * day - 10800000;
    for (let i = -1; i <= 3; i++) { const m = Date.UTC(b.getUTCFullYear(), b.getUTCMonth() + i, 1); o[new Date(m).toISOString().slice(0, 7)] = m - 10800000; }
    return o;
}
/* fair:end */
export { fairScore, fairCaps, fairDay };
